import Foundation

/// Facts the pass resolver works out but the gamebook does not keep. They are only used to resolve a fumble.
struct PocketRush {
    let rusher: Athlete
    /// The step from threatening the throw to touching the passer, and when he would touch him.
    let lastStep, contact: Double
    var block: RushProximity.BlockDrive? = nil
}

/// A spot measured from the line of scrimmage: yards downfield and yards across the field from the snap.
struct FieldPoint: Equatable {
    var depth, width: Double
    func distance(to other: FieldPoint) -> Double { hypot(depth - other.depth, width - other.width) }
}

/// Where a completed pass put the receiver and the players chasing him.
struct CatchRun {
    let catchPoint: FieldPoint
    /// The throw's flight, and the receiver's run from the catch to the contact, in seconds.
    let flight, afterCatch: Double
    let yardsAfterCatch: Int
    /// Pass defenders as they stood at the throw: the free underneath zones, the supporting safety and the free deep safeties.
    var pursuers: [ReceptionPursuer] = []
    /// The defender who reached the catch point and his distance from the receiver at the catch.
    var marker: (defender: Athlete, distance: Double)?
    /// The passer's depth behind the line at the throw.
    let pocketDepth: Double
}

/// Where a scramble left the pocket.
struct ScrambleRun {
    let takeoffDepth: Double
    let lane: RushLane
    /// The underneath defender in that lane and the yard line where he met the passer.
    let cover: Athlete?
    let coverMet: Int?
    /// The charted rushers, and the one who flushed the passer if pressure caused the scramble.
    let rushers: [Athlete]
    let pressuredBy: Athlete?

    /// The same lane width and running speed the goal-line pursuit uses.
    var laneWidth: Double { lane == .interior ? 2.5 : 7.0 }
    func runTime(_ passer: Athlete, yards: Int) -> Double {
        hypot(takeoffDepth + Double(yards), laneWidth) / max(4.8, 6.6 + (passer.skills.speed - 70) * 0.055)
    }
}

struct PassContactFacts {
    var rushes: [PocketRush] = []
    var sackPocket: PocketMovement?
    /// How far the receiver ran upfield after beating the first defender.
    var missedTackleGap: Int?
    var catchRun: CatchRun?
    var scramble: ScrambleRun?
    /// Where the pass defenders stood at the throw of an intercepted pass. The catch point is the ball's,
    /// and nothing after the catch is recorded here.
    var interception: CatchRun?
}

/// Who reaches a ball knocked loose by contact. Recovery ends the play at the contact spot.
///
/// A player can recover only if the play limits his distance or arrival time. No value here depends
/// on his team, only on what he was doing. On a catch the pass defenders start from where the
/// coverage put them at the throw, with the engine's own pursuit speed and reaction, and the passer
/// and the line start from the pocket and the line once the ball is thrown. On a scramble the
/// underneath defender trails from where he met the passer, and the rushers and the line chase from
/// the pocket and the line. Receivers away from the ball are not placed by the play and are left out.
/// Ball travel, balls out of bounds, return yards and end-zone recoveries are not modeled, so this
/// does not finish #35. Every time below is an assumption unless it says the engine recorded it.
enum LooseBall {
    struct Assumptions {
        /// Random time to find and secure the ball.
        var spread = 0.75
        /// Scales the awareness and hands terms.
        var ratings = 1.0
        /// Extra delay for the carrier on top of the reaction the play gives him.
        var carrierDelay = 0.0
        /// Time for an engaged or uncharted blocker to turn around.
        var turn = 0.0...0.5
        /// Time to get up after a missed tackle.
        var getUp = 0.0...1.0
        /// A fixed place within every range, or nil to draw one.
        var place: Double?
        /// A fixed strip time between the forcer's contact and control of the passer, or nil to draw one.
        var strip: Double?
        /// Scales running times.
        var pace = 1.0
        /// Share of the carrier's top speed the ball keeps when it comes out.
        var carry = 0.5
        /// Largest speed, in yards per second, of the pop in a random direction when it comes out.
        var pop = 4.0
        /// How fast the bouncing ball slows on the ground, in yards per second squared.
        var slowing = 6.0
    }

    enum Role: String {
        case carrier, tackler, arrived, cleared, engagedRusher, engagedBlocker, beatenBlocker
        case otherRusher, otherBlocker, missedTackler, escort
        case marker, pursuer, passer, lineman, trailing, chaser
    }

    /// How a player placed on the field gets to a spot after the ball comes loose.
    enum Approach {
        /// From a standing start at `origin`, `delay` seconds after the ball came loose. A negative delay
        /// means he was already running toward it.
        case run(from: FieldPoint, delay: Double)
        /// A pass defender as he stood at the throw, `elapsed` seconds before the ball came loose.
        case pursuit(ReceptionPursuer, elapsed: Double)
        /// Any other recorded path: seconds after the ball came loose until he is within reach of a spot.
        case path((FieldPoint) -> Double)
    }

    struct Contender {
        let player: Athlete
        let defense: Bool
        let role: Role
        /// Time to reach the ball, including any turn or get-up time.
        let arrival: Double
        /// Where he starts. Without it he reaches the ball at `arrival` wherever it is.
        var approach: Approach? = nil

        /// Seconds after the ball comes loose until he can reach `spot`.
        func arrival(at spot: FieldPoint, pace: Double = 1) -> Double {
            approach.map { LooseBall.arrival($0, of: player, at: spot, pace: pace) } ?? arrival
        }
    }

    /// Each draw belongs to one player and one purpose, so adding a player never changes another's draw.
    struct Draws {
        enum Purpose: UInt64 { case find = 1, place, turn, getUp, strip, pop, direction, snap, rise }
        let key: UInt64
        func unit(_ purpose: Purpose, _ id: Int = 0) -> Double {
            var source = RandomSource(seed: key ^ (UInt64(truncatingIfNeeded: id) &* 0xd6e8feb86659fd93)
                                        ^ (purpose.rawValue &* 0xa24baed4963ee407))
            return source.unit()
        }
    }

    /// A player reaches the ball once he is within arm's length, the reach the engine uses for a tackle.
    static let reach = 1.0

    /// Seconds after the ball comes loose until this player is within reach of `spot`, or infinity.
    static func arrival(_ approach: Approach, of player: Athlete, at spot: FieldPoint, pace: Double = 1) -> Double {
        switch approach {
        case let .run(origin, delay):
            return max(0, delay + RushApproach.runTime(origin.distance(to: spot) - reach, player) * pace)
        case let .pursuit(pursuer, elapsed):
            func near(_ t: Double) -> Bool { pursuer.distanceAtArrival(width: spot.width, depth: spot.depth, flight: elapsed + t) <= reach }
            if near(0) { return 0 }
            var low = 0.0, high = 8.0
            guard near(high) else { return .infinity }
            for _ in 0..<40 {
                let middle = (low + high) / 2
                if near(middle) { high = middle } else { low = middle }
            }
            return high
        case let .path(time):
            return max(0, time(spot))
        }
    }

    static func winner(_ contenders: [Contender], draws: Draws, assuming a: Assumptions = Assumptions()) -> Contender? {
        func finish(_ c: Contender) -> Double {
            let ability = (75 - c.player.skills.awareness) * 0.005 + (70 - c.player.skills.hands) * 0.003
            return c.arrival + a.spread * draws.unit(.find, c.player.id) + a.ratings * ability
        }
        // The earliest finish wins. An exact tie goes to the lower player ID.
        var best: (contender: Contender, time: Double)?
        for contender in contenders {
            let time = finish(contender)
            if let current = best {
                if time > current.time { continue }
                if time == current.time && contender.player.id > current.contender.player.id { continue }
            }
            best = (contender, time)
        }
        return best?.contender
    }

    /// Where the carrier was met, from the line of scrimmage.
    static func contact(_ event: PlayEvent, facts: PassContactFacts) -> FieldPoint {
        if event.kind == .completion, let run = facts.catchRun {
            return FieldPoint(depth: run.catchPoint.depth + Double(run.yardsAfterCatch), width: run.catchPoint.width)
        }
        if event.kind == .scramble, let run = facts.scramble { return FieldPoint(depth: Double(event.yards), width: run.laneWidth) }
        return FieldPoint(depth: Double(event.yards), width: 0)
    }

    static func contenders(_ event: PlayEvent, group: Formation, carrier: Athlete, tacklers: [Athlete], forcer: Athlete,
                           facts: PassContactFacts, draws: Draws, assuming a: Assumptions = Assumptions()) -> [Contender] {
        let contact = contact(event, facts: facts)
        var pool = [fumbler(event, carrier: carrier, forcer: forcer, contact: contact, facts: facts, draws: draws, assuming: a)]
        // The players bringing down the passer are still wrapping him when an early strip comes out.
        // Their race starts when that tackle ends. Other contact types don't record a wrap interval.
        let wrap: Double
        if event.kind == .sack, let finish = sackStrip(event, facts: facts, forcer: forcer, draws: draws, assuming: a) {
            wrap = max(0, finish.secured - finish.strip)
        } else {
            wrap = 0
        }
        pool += tacklers.map {
            Contender(player: $0, defense: true, role: .tackler, arrival: wrap, approach: .run(from: contact, delay: wrap))
        }
        /// A player known only by his time is placed that far up the field (side 1, toward the line) or behind the contact (side -1).
        func add(_ player: Athlete?, defense: Bool, _ role: Role, _ arrival: Double, _ approach: Approach? = nil, side: Double = 1) {
            guard let player, arrival.isFinite, !pool.contains(where: { $0.player.id == player.id }) else { return }
            let away = arrival <= 0 ? 0 : reach + RushApproach.runDistance(arrival / a.pace, player)
            let path = approach ?? .run(from: FieldPoint(depth: contact.depth + side * away, width: contact.width), delay: min(0, arrival))
            pool.append(Contender(player: player, defense: defense, role: role, arrival: arrival, approach: path))
        }
        func offense(_ id: Int?) -> Athlete? { group.offense.first { $0.id == id } }
        func defense(_ id: Int?) -> Athlete? { group.defense.first { $0.id == id } }
        func place(_ id: Int) -> Double { a.place ?? draws.unit(.place, id) }
        func drawn(_ range: ClosedRange<Double>, _ purpose: Draws.Purpose, _ id: Int) -> Double {
            range.lowerBound + (range.upperBound - range.lowerBound) * draws.unit(purpose, id)
        }
        func run(_ yards: Double, _ player: Athlete) -> Double { RushApproach.runTime(yards, player) * a.pace }
        func locate(_ player: Athlete?, defense: Bool, _ role: Role, _ approach: Approach, at spot: FieldPoint) {
            guard let player else { return }
            add(player, defense: defense, role, arrival(approach, of: player, at: spot, pace: a.pace), approach)
        }

        switch event.kind {
        case .sack:
            addPocket(event, group: group, facts: facts, forcer: forcer, tacklers: tacklers, draws: draws, assuming: a, contact: contact,
                      turn: { drawn(a.turn, .turn, $0) }, locate: { locate($0, defense: $1, $2, $3, at: contact) },
                      add: { add($0, defense: $1, $2, $3) })
        case .completion:
            guard let pass = event.pass else { break }
            if let gap = facts.missedTackleGap, let missed = defense(pass.catchPursuit?.beatenDefenderID) {
                let getUp = drawn(a.getUp, .getUp, missed.id)
                // He is that far behind the contact and gets up before he chases.
                let behind = FieldPoint(depth: contact.depth - Double(gap) - reach, width: contact.width)
                add(missed, defense: true, .missedTackler, run(Double(gap), missed) + getUp, .run(from: behind, delay: getUp))
            }
            // His opponent made the tackle, so the escort was nearby. How near is weak evidence.
            if let block = pass.screenBlock, let air = pass.targetAirYards, let escort = offense(block.blockerID),
               tacklers.contains(where: { $0.id == block.defenderID }) {
                let farthest = Double(max(1, event.yards - air))
                add(escort, defense: false, .escort, run(farthest * place(escort.id), escort), side: -1)
            }
            guard let catchRun = facts.catchRun else { break }
            if let marker = catchRun.marker {
                // He chased the receiver from where he was at the catch.
                let spot = ReceptionPursuer(defender: marker.defender, width: catchRun.catchPoint.width,
                                            depth: catchRun.catchPoint.depth - marker.distance)
                locate(marker.defender, defense: true, .marker, .pursuit(spot, elapsed: catchRun.afterCatch), at: contact)
            }
            let sinceThrow = catchRun.flight + catchRun.afterCatch
            for pursuer in catchRun.pursuers {
                locate(pursuer.defender, defense: true, .pursuer, .pursuit(pursuer, elapsed: sinceThrow), at: contact)
            }
            // The passer and the line start toward the receiver once they read the throw.
            func start(_ player: Athlete) -> Double { ReceptionPursuer.reaction(player) - sinceThrow }
            locate(group.passer, defense: false, .passer,
                   .run(from: FieldPoint(depth: -catchRun.pocketDepth, width: 0), delay: start(group.passer)), at: contact)
            for lineman in group.offense[2...6] {
                locate(lineman, defense: false, .lineman, .run(from: FieldPoint(depth: 0, width: 0), delay: start(lineman)), at: contact)
            }
        case .run:
            // A defender who missed the runner is that far behind and gets up first.
            if let first = event.firstRunContact, first.escaped, let line = first.yardsFromLine, event.yards > line,
               let missed = defense(first.defenderID) {
                let gap = Double(event.yards - line), getUp = drawn(a.getUp, .getUp, missed.id)
                add(missed, defense: true, .missedTackler, run(gap, missed) + getUp,
                    .run(from: FieldPoint(depth: contact.depth - gap - reach, width: contact.width), delay: getUp))
            }
            // Both lines meet at the line of scrimmage. A player facing away from the ball turns first.
            for (slots, unit, onDefense) in [(Array(2...6), group.offense, false), (Array(0...3), group.defense, true)] {
                for slot in slots where unit.indices.contains(slot) {
                    let player = unit[slot]
                    let facingAway = onDefense ? contact.depth > 0 : contact.depth < 0
                    locate(player, defense: onDefense, onDefense ? .otherRusher : .otherBlocker,
                           .run(from: FieldPoint(depth: 0, width: 0), delay: facingAway ? drawn(a.turn, .turn, player.id) : 0), at: contact)
                }
            }
        case .scramble:
            guard let scramble = facts.scramble else { break }
            addScramble(event, group: group, scramble: scramble, carrier: carrier,
                        locate: { locate($0, defense: $1, $2, $3, at: $4) }, turn: { drawn(a.turn, .turn, $0) },
                        place: place, run: run, add: { add($0, defense: $1, $2, $3, side: -1) })
        default:
            break
        }
        return pool
    }

    /// How long the fumbler needs before he goes after his own loose ball, and where he starts.
    ///
    /// He feels the ball leave his hands the way the intended receiver sees a pass picked off in front of
    /// him: the interception return's sight time for a player at the ball, and its awareness term. What
    /// else holds him back comes from the play. A passer stripped before the sack was secured is still
    /// being taken down until it is. A runner who lost the ball with nobody touching him was not going
    /// down, so he brakes from full speed first, as the receiver has to stop his route.
    static func fumbler(_ event: PlayEvent, carrier: Athlete, forcer: Athlete, contact: FieldPoint, facts: PassContactFacts,
                        draws: Draws, assuming a: Assumptions = Assumptions()) -> Contender {
        let feel = max(0.05, 0.12 + (68 - carrier.skills.awareness) * 0.006)
        var origin = contact, delay = feel
        if forcer.id == carrier.id {
            let pace = RushApproach.topSpeed(carrier), braking = max(3, 4.65 + (carrier.skills.speed - 68) * 0.032)
            origin.depth += pace * feel + pace * pace / (2 * braking)
            delay += pace / braking
        } else if event.kind == .sack, let sack = sackStrip(event, facts: facts, forcer: forcer, draws: draws, assuming: a) {
            delay += max(0, sack.secured - sack.strip)
        }
        delay += a.carrierDelay
        return Contender(player: carrier, defense: false, role: .carrier, arrival: delay, approach: .run(from: origin, delay: delay))
    }

    /// When the ball came out on a strip sack: after the forcer arrived and before the passer was under control.
    static func sackStrip(_ event: PlayEvent, facts: PassContactFacts, forcer: Athlete, draws: Draws,
                          assuming a: Assumptions = Assumptions()) -> (strip: Double, secured: Double)? {
        guard let finish = event.pass?.sackFinish else { return nil }
        let began = facts.rushes.first { $0.rusher.id == forcer.id }?.contact ?? finish.firstContact
        return (began + max(0, finish.securedAt - began) * (a.strip ?? draws.unit(.strip)), finish.securedAt)
    }

    /// Everyone who blocked or rushed in a charted duel on this dropback.
    private static func duels(_ event: PlayEvent) -> [(blocker: Int?, rusher: Int?)] {
        guard let pass = event.pass else { return [] }
        var duels: [(blocker: Int?, rusher: Int?)] = [(event.blockerID, event.rusherID)]
        if let other = pass.otherRush { duels.append((other.blockerID, other.rusherID)) }
        if let blitz = pass.blitz {
            if let displaced = blitz.displaced { duels.append((displaced.blockerID, displaced.rusherID)) }
            duels.append((blitz.blockerID, blitz.rusherID))
        }
        if let pickup = pass.pickup, pickup.madeContact { duels.append((pickup.playerID, pickup.opponentID)) }
        if let help = pass.interiorSupport { duels.append((help.helperID, help.rusherID)) }
        return duels
    }

    /// The passer ran from the pocket and was met `event.yards` from the line. The underneath defender
    /// trails from where they met. The rusher who flushed him was at the pocket. Every other rusher is
    /// somewhere between the line and the pocket with his blockers, and the other linemen too. They all
    /// turn and chase once he leaves.
    private static func addScramble(_ event: PlayEvent, group: Formation, scramble: ScrambleRun, carrier: Athlete,
                                    locate: (Athlete?, Bool, Role, Approach, FieldPoint) -> Void, turn: (Int) -> Double,
                                    place: (Int) -> Double, run: (Double, Athlete) -> Double,
                                    add: (Athlete?, Bool, Role, Double) -> Void) {
        let contact = FieldPoint(depth: Double(event.yards), width: scramble.laneWidth)
        if let cover = scramble.cover, let met = scramble.coverMet, event.yards > met {
            add(cover, true, .trailing, run(Double(event.yards - met), cover))
        }
        let running = scramble.runTime(carrier, yards: event.yards)
        func between(_ id: Int) -> FieldPoint { FieldPoint(depth: -scramble.takeoffDepth * place(id), width: 0) }
        let duels = Self.duels(event)
        let missedPickup = event.pass?.pickup.flatMap { $0.madeContact ? nil : $0.playerID }
        for rusher in scramble.rushers {
            let origin = rusher.id == scramble.pressuredBy?.id ? FieldPoint(depth: -scramble.takeoffDepth, width: 0) : between(rusher.id)
            locate(rusher, true, .chaser, .run(from: origin, delay: turn(rusher.id) - running), contact)
            for id in duels.filter({ $0.rusher == rusher.id }).compactMap(\.blocker) where id != missedPickup {
                guard let blocker = group.offense.first(where: { $0.id == id }) else { continue }
                locate(blocker, false, .lineman, .run(from: origin, delay: turn(blocker.id) - running), contact)
            }
        }
        for (slots, unit, onDefense) in [(Array(2...6), group.offense, false), (Array(0...3), group.defense, true)] {
            for slot in slots where unit.indices.contains(slot) {
                let player = unit[slot]
                guard player.id != missedPickup else { continue }
                locate(player, onDefense, onDefense ? .chaser : .lineman, .run(from: between(player.id), delay: turn(player.id) - running), contact)
            }
        }
    }

    // Uncharted linemen keep their pass-set slots. On defense the front is listed from the right
    // tackle's side to the left tackle's side. The guards and center form the front of the
    // pocket. The tackles keep the same additional depth as their vertical sets.
    private static let blockerWidths = [-3.4, -1.65, 0, 1.65, 3.4]
    private static let rusherWidths = [3.65, 1.3, -1.3, -3.65]

    private static func pocketSlot(_ slot: Int, defense: Bool, frontDepth: Double) -> FieldPoint {
        let widths = defense ? rusherWidths : blockerWidths
        let edge = slot == widths.startIndex || slot == widths.index(before: widths.endIndex)
        let extraDepth = edge ? RushProximity.blockDepth(.edge) - RushProximity.blockDepth(.interior) : 0
        let behindLine = frontDepth + extraDepth
        // The offensive lineman is between the defender in his lane and the passer.
        return FieldPoint(depth: -behindLine + (defense ? reach : 0), width: widths[slot])
    }

    private static func addPocket(_ event: PlayEvent, group: Formation, facts: PassContactFacts, forcer: Athlete,
                                  tacklers: [Athlete], draws: Draws, assuming a: Assumptions, contact: FieldPoint, turn: (Int) -> Double,
                                  locate: (Athlete?, Bool, Role, Approach) -> Void,
                                  add: (Athlete?, Bool, Role, Double) -> Void) {
        guard let pass = event.pass, let strip = sackStrip(event, facts: facts, forcer: forcer, draws: draws, assuming: a)?.strip
        else { return }
        let missedPickup = pass.pickup.flatMap { $0.madeContact ? nil : $0.playerID }
        let duels = Self.duels(event)
        let setDepth = facts.sackPocket?.setDepth ?? Double(abs(event.yards))
        let front = PocketMovement.frontDepth(setDepth: setDepth)

        func offensiveSlot(_ player: Athlete) -> FieldPoint? {
            guard let slot = group.offense.firstIndex(where: { $0.id == player.id }), (2...6).contains(slot) else { return nil }
            return pocketSlot(slot - 2, defense: false, frontDepth: front)
        }
        func defensiveSlot(_ player: Athlete) -> FieldPoint? {
            guard let slot = group.defense.firstIndex(where: { $0.id == player.id }), (0...3).contains(slot) else { return nil }
            return pocketSlot(slot, defense: true, frontDepth: front)
        }

        for rush in facts.rushes {
            let rusher = rush.rusher
            let remaining = rush.contact - strip
            let atContact = tacklers.contains { $0.id == rusher.id }
            let cleared = atContact || remaining <= rush.lastStep
            let blockers = duels.filter { $0.rusher == rusher.id }.compactMap { duel in
                group.offense.first { $0.id == duel.blocker && $0.id != missedPickup }
            }
            // The pressure chart is symmetric around the passer. Match the pair to the side it
            // actually lined up on, preferring the blocker and then the defensive front slot.
            let width = blockers.compactMap(offensiveSlot).first { $0.width != 0 }?.width
                ?? defensiveSlot(rusher)?.width ?? RunFitArrival.playSide(group)
            let side = width < 0 ? -1.0 : 1.0
            let leftBlockAt = max(0, rush.contact - rush.lastStep)
            let drivePoint: FieldPoint?
            if let block = rush.block, let passer = facts.sackPocket {
                drivePoint = block.position(at: min(strip, leftBlockAt), passer: passer, rusher: rusher, side: side)
            } else {
                drivePoint = nil
            }

            if atContact || remaining <= 0 {
                if !atContact { add(rusher, true, .arrived, 0) }
            } else if cleared {
                add(rusher, true, .cleared, remaining)
            } else if let origin = drivePoint ?? defensiveSlot(rusher) {
                locate(rusher, true, .engagedRusher, .run(from: origin, delay: 0))
            } else {
                add(rusher, true, .chaser, remaining)
            }

            // The blocker's side of contact is a step toward the passer. A beaten blocker can
            // already be turning and chasing the sack from there while his rusher closes.
            for blocker in blockers {
                let start = drivePoint.map { FieldPoint(depth: $0.depth - reach, width: $0.width) }
                    ?? offensiveSlot(blocker)
                guard let start else { continue }
                var origin = start, delay = turn(blocker.id)
                if cleared, drivePoint != nil {
                    delay -= max(0, strip - leftBlockAt)
                    let distance = start.distance(to: contact)
                    if delay < 0, distance > reach {
                        let travel = min(distance - reach, RushApproach.runDistance(-delay / a.pace, blocker))
                        let fraction = travel / distance
                        origin = FieldPoint(depth: start.depth + (contact.depth - start.depth) * fraction,
                                            width: start.width + (contact.width - start.width) * fraction)
                    }
                    delay = max(0, delay)
                }
                locate(blocker, false, cleared ? .beatenBlocker : .engagedBlocker, .run(from: origin, delay: delay))
            }
        }

        guard pass.screen == nil else { return }
        for slot in blockerWidths.indices where group.offense.indices.contains(slot + 2) {
            let player = group.offense[slot + 2]
            guard player.id != missedPickup else { continue }
            locate(player, false, .otherBlocker, .run(from: pocketSlot(slot, defense: false, frontDepth: front), delay: turn(player.id)))
        }
        for slot in rusherWidths.indices where group.defense.indices.contains(slot) {
            locate(group.defense[slot], true, .otherRusher, .run(from: pocketSlot(slot, defense: true, frontDepth: front), delay: 0))
        }
    }
}
