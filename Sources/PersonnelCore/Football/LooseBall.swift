import Foundation

/// Facts the pass resolver works out but the gamebook does not keep. They are only used to resolve a fumble.
struct PocketRush {
    let rusher: Athlete
    /// The step from threatening the throw to touching the passer, and when he would touch him.
    let lastStep, contact: Double
    /// His speed toward the passer as he threatened: running from a clean trip, or a shed block's pace. Charts nothing.
    var entry: Double? = nil
    var block: RushProximity.Lane? = nil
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
    /// The defender credited with the stop after a missed tackle was not there in time (#435). A receiver who
    /// reaches the sideline first goes out untouched, so he is credited with nothing.
    var stopUnreached = false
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
    /// Where the passer intended to set, before his rush reaction moved the sack.
    var sackSetDepth: Double?
    var sackPocket: PocketMovement?
    /// How far the receiver ran upfield after beating the first defender.
    var missedTackleGap: Int?
    var catchRun: CatchRun?
    var scramble: ScrambleRun?
    /// Where the pass defenders stood at the throw of an intercepted pass. The catch point is the ball's,
    /// and nothing after the catch is recorded here.
    var interception: CatchRun?
}

/// What a designed run works out about its runner. The gamebook does not keep it; only a fumble uses it.
struct RunContactFacts {
    /// The runner's path across the field and his clock from the snap. A run that raced its support players
    /// to the runner uses that same track.
    let track: RunSupportTrack
    /// The seed, shell and safety call the run gives its support players.
    let supportSeed: UInt64
    let shell: Coverage
    let safetyDown: Bool
    var goalLine: Int? = nil
}

/// Who reaches a ball knocked loose by contact. Recovery ends the play at the contact spot.
///
/// A player can recover only if the play limits his distance or arrival time. No value here depends
/// on his team, only on what he was doing. On a catch the pass defenders start from where the
/// coverage put them at the throw, with the engine's own pursuit speed and reaction, and the passer
/// and the line start from the pocket and the line once the ball is thrown. On a scramble the
/// underneath defender trails from where he met the passer, and the rushers and the line chase from
/// the pocket and the line. On a designed run both lines meet where the runner crossed the line, and the
/// second level and the secondary chase him from the snap as the run placed them. Receivers away from the
/// ball are not placed by the play and are left out.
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
        /// The lead on the nearest opponent a recoverer needs to pick the ball up and run instead of falling on it.
        var scoopRoom = 0.15
        /// Time to gather a bouncing ball on the move.
        var gather = 0.1...0.4
        /// A fixed chance that a chaser who reaches the runner brings him down, or nil to judge each chaser.
        var tackle: Double?
        /// The chance that a teammate at the ball picks up the nearest chaser.
        var escort = 0.5
        /// Extra time the fumbler needs to get out from under the tackle before he can chase.
        var pinned = 1.0
        /// Running time a missed tackle costs the runner.
        var stumble = 0.25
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
        case secondLevel, support, stalker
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
        enum Purpose: UInt64 { case find = 1, place, turn, getUp, strip, pop, direction, snap, rise, read, tackle, escort }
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

    /// Where the carrier was met, from the line of scrimmage. A designed runner is on his track.
    static func contact(_ event: PlayEvent, facts: PassContactFacts, run: RunContactFacts? = nil) -> FieldPoint {
        if event.kind == .run, let run { return FieldPoint(depth: Double(event.yards), width: run.track.width(at: Double(event.yards))) }
        if event.kind == .completion, let run = facts.catchRun {
            return FieldPoint(depth: run.catchPoint.depth + Double(run.yardsAfterCatch), width: run.catchPoint.width)
        }
        if event.kind == .scramble, let run = facts.scramble { return FieldPoint(depth: Double(event.yards), width: run.laneWidth) }
        return FieldPoint(depth: Double(event.yards), width: 0)
    }

    static func contenders(_ event: PlayEvent, group: Formation, carrier: Athlete, tacklers: [Athlete], forcer: Athlete,
                           facts: PassContactFacts, run carry: RunContactFacts? = nil, draws: Draws,
                           assuming a: Assumptions = Assumptions()) -> [Contender] {
        let contact = contact(event, facts: facts, run: carry)
        var pool = [fumbler(event, carrier: carrier, forcer: forcer, contact: contact, facts: facts, draws: draws, assuming: a)]
        pool += tacklers.map { Contender(player: $0, defense: true, role: .tackler, arrival: 0, approach: .run(from: contact, delay: 0)) }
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
            addPocket(event, group: group, facts: facts, forcer: forcer, tacklers: tacklers, draws: draws, assuming: a,
                      place: place, turn: { drawn(a.turn, .turn, $0) }, run: run,
                      add: { add($0, defense: $1, $2, $3) }, locate: locate)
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
            // Both lines meet at the line of scrimmage, where the runner's track crosses it. A player facing
            // away from the ball turns first.
            if let carry, let blocks = event.runBlocks {
                for (player, approach) in blocked(blocks, group: group, run: carry, at: contact, draws: draws, assuming: a) {
                    locate(player.athlete, defense: player.defense, approach.role, approach.path, at: contact)
                }
            }
            let attack = FieldPoint(depth: 0, width: carry?.track.widthAtLine ?? 0)
            for (slots, unit, onDefense) in [(Array(2...6), group.offense, false), (Array(0...3), group.defense, true)] {
                for slot in slots where unit.indices.contains(slot) {
                    let player = unit[slot]
                    let facingAway = onDefense ? contact.depth > 0 : contact.depth < 0
                    locate(player, defense: onDefense, onDefense ? .otherRusher : .otherBlocker,
                           .run(from: attack, delay: facingAway ? drawn(a.turn, .turn, player.id) : 0), at: contact)
                }
            }
            guard let carry else { break }
            for (player, approach) in pursuit(of: carry, group: group, at: contact, draws: draws) {
                locate(player, defense: true, approach.role, approach.path, at: contact)
            }
            for (player, approach) in stalks(of: carry, group: group, at: contact, draws: draws, assuming: a) {
                locate(player, defense: false, approach.role, approach.path, at: contact)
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

    /// The charted blocks when the ball comes out. A pair still engaged stands where they met and each turns to the ball;
    /// a blocker still on his way is that far along his path; a defender who got off chases the runner from where he
    /// shed the block, at his own pace since then. A defender not yet reached is left to the pursuit.
    static func blocked(_ blocks: [RunBlock], group: Formation, run: RunContactFacts, at contact: FieldPoint, draws: Draws,
                        assuming a: Assumptions) -> [((athlete: Athlete, defense: Bool), (role: Role, path: Approach))] {
        let loose = run.track.clock(at: contact.depth)
        func turn(_ player: Athlete) -> Double { a.turn.lowerBound + (a.turn.upperBound - a.turn.lowerBound) * draws.unit(.turn, player.id) }
        var placed: [((athlete: Athlete, defense: Bool), (role: Role, path: Approach))] = []
        for block in blocks {
            guard let blocker = group.offense.first(where: { $0.id == block.blockerID }),
                  let onLine = group.defense.first(where: { $0.id == block.defenderID }),
                  let contactTime = block.contactTenths.map({ Double($0) / 10 }),
                  let lined = RunBlocking.alignment(of: blocker, in: group, safetyDown: run.safetyDown),
                  let first = RunBlocking.alignment(of: onLine, in: group, safetyDown: run.safetyDown) else { continue }
            // Linemen meet just across the ball; a second-level defender is met where he lined up.
            func meeting(_ point: FieldPoint) -> FieldPoint { point.depth < 2 ? FieldPoint(depth: 0.5, width: point.width) : point }
            var defender = onLine, meet = meeting(first), from = lined, setOff = 0.0
            // A double team's climber or a chipping end works on the man he is charted on until he leaves, then on
            // his second-level defender from there.
            if let up = block.climbsTo.flatMap({ id in group.defense.first { $0.id == id } }), let leaves = block.climbTenths.map({ Double($0) / 10 }),
               let second = RunBlocking.alignment(of: up, in: group, safetyDown: run.safetyDown) {
                if loose < leaves {
                    placed.append(((blocker, false), (.engagedBlocker,
                        .run(from: meet, delay: contact.depth < meet.depth ? turn(blocker) : 0))))
                    continue
                }
                (defender, from, meet, setOff) = (up, meet, meeting(second), leaves)
            }
            if loose < contactTime {
                let share = max(0, min(1, (loose - setOff) / max(0.01, contactTime - setOff)))
                let along = FieldPoint(depth: from.depth + (meet.depth - from.depth) * share, width: from.width + (meet.width - from.width) * share)
                placed.append(((blocker, false), (.otherBlocker, .run(from: along, delay: 0))))
                continue
            }
            let shed = block.shedTenths.map { Double($0) / 10 }
            // The defender faces the backfield and the blocker faces downfield, so whoever has the ball behind him turns.
            let defenderTurn = contact.depth > meet.depth ? turn(defender) : 0
            let blockerTurn = contact.depth < meet.depth ? turn(blocker) : 0
            if let shed, shed <= loose {
                // Each chases from the moment the block came apart, after turning if the ball is behind him, as a pair
                // still engaged would.
                let go = shed + defenderTurn
                placed.append(((defender, true), (.cleared, chasing(contact, from: meet, reach: reach, at: loose,
                    time: { go + RushApproach.runTime($0, defender) }, covered: { RushApproach.runDistance(max(0, $0 - go), defender) }))))
                let react = shed + blockerTurn
                placed.append(((blocker, false), (.beatenBlocker, chasing(contact, from: meet, reach: reach, at: loose,
                    time: { react + RushApproach.runTime($0, blocker) }, covered: { RushApproach.runDistance(max(0, $0 - react), blocker) }))))
            } else {
                placed.append(((defender, true), (.engagedRusher, .run(from: meet, delay: defenderTurn))))
                placed.append(((blocker, false), (.engagedBlocker, .run(from: meet, delay: blockerTurn))))
            }
        }
        return placed
    }

    /// The rest of the defense chases the runner from the snap, as the run raced them to him: the second level
    /// from its alignment in the box, once it reads the run, and the other defensive backs by the run's own
    /// support approach. Each one's read time is his own draw. The ball comes out when the runner reaches the
    /// contact on his clock. A defender who got to the runner by then is at the tackle; one still on his way
    /// is where his run toward the runner has taken him, and goes on from there.
    static func pursuit(of run: RunContactFacts, group: Formation, at contact: FieldPoint,
                        draws: Draws) -> [(Athlete, (role: Role, path: Approach))] {
        let loose = run.track.clock(at: contact.depth)
        var chase: [(Athlete, (role: Role, path: Approach))] = []
        let fitters = RunFitArrival.fitters(in: group, safetyDown: run.safetyDown).filter { group.defense.indices.contains($0.slot) }
        for fitter in fitters {
            let player = group.defense[fitter.slot]
            let origin = FieldPoint(depth: fitter.depth, width: fitter.width)
            let trigger = HandoffGapRead.trigger(player, unit: draws.unit(.read, player.id)), speed = HandoffGapRead.speed(player)
            chase.append((player, (.secondLevel, chasing(contact, from: origin, reach: reach, at: loose,
                time: { HandoffGapRead.time(toCover: $0, trigger: trigger, speed: speed) },
                covered: { HandoffGapRead.distance(after: $0, trigger: trigger, speed: speed) }))))
        }
        let boxed = Set(fitters.map(\.slot))
        for slot in (group.personnel.nickel ? 6 : 7)...10 where group.defense.indices.contains(slot) && !boxed.contains(slot) {
            let support = RunSupportApproach(group: group, slot: slot, shell: run.shell, singleHigh: run.safetyDown,
                                            seed: run.supportSeed, goalLine: run.goalLine)
            let initial = support.initialSpeed(width: contact.width, depth: contact.depth)
            chase.append((support.player, (.support, chasing(contact, from: FieldPoint(depth: support.depth, width: support.width),
                reach: RunSupportApproach.reach, at: loose,
                time: { support.time(toClose: $0, initial: initial) }, covered: { support.closed(after: $0, initial: initial) }))))
        }
        return chase
    }

    /// The receivers block the corners and the slot defender the run's support approach has them stalk. Until his man
    /// gets off the stalk the receiver is on him where the defender stood; after that he chases the runner from there,
    /// from the same moment, turning first if the ball is behind him. A defensive back with no receiver on him has none.
    static func stalks(of run: RunContactFacts, group: Formation, at contact: FieldPoint, draws: Draws,
                       assuming a: Assumptions) -> [(Athlete, (role: Role, path: Approach))] {
        let loose = run.track.clock(at: contact.depth)
        let boxed = Set(RunFitArrival.fitters(in: group, safetyDown: run.safetyDown).map(\.slot))
        var placed: [(Athlete, (role: Role, path: Approach))] = []
        for slot in (group.personnel.nickel ? 6 : 7)...8 where group.defense.indices.contains(slot) && !boxed.contains(slot) {
            let receiver = group.offense[slot == 6 ? 9 : slot]
            guard receiver.position == .wr || receiver.position == .te else { continue }
            let support = RunSupportApproach(group: group, slot: slot, shell: run.shell, singleHigh: run.safetyDown,
                                            seed: run.supportSeed, goalLine: run.goalLine)
            let spot = FieldPoint(depth: support.depth, width: support.width)
            let turn = contact.depth < spot.depth
                ? a.turn.lowerBound + (a.turn.upperBound - a.turn.lowerBound) * draws.unit(.turn, receiver.id) : 0
            if loose < support.readTime {
                placed.append((receiver, (.stalker, .run(from: spot, delay: turn))))
            } else {
                let react = support.readTime + turn
                placed.append((receiver, (.stalker, chasing(contact, from: spot, reach: reach, at: loose,
                    time: { react + RushApproach.runTime($0, receiver) }, covered: { RushApproach.runDistance(max(0, $0 - react), receiver) }))))
            }
        }
        return placed
    }

    /// A defender who ran straight at the contact from `origin`. `time` gives the seconds from the snap until he has
    /// run a distance and `covered` the distance he has run by a time; `reach` is how close he must get.
    static func chasing(_ contact: FieldPoint, from origin: FieldPoint, reach: Double, at loose: Double,
                        time: @escaping (Double) -> Double, covered: (Double) -> Double) -> Approach {
        let gap = origin.distance(to: contact), needed = max(0, gap - reach)
        func along(_ yards: Double) -> FieldPoint {
            gap > 0 ? FieldPoint(depth: origin.depth + (contact.depth - origin.depth) * yards / gap,
                                 width: origin.width + (contact.width - origin.width) * yards / gap) : origin
        }
        // He made it to the runner and is in the pile at the tackle.
        if time(needed) <= loose { return .run(from: along(needed), delay: 0) }
        // He is still running, and keeps his pace on the way to wherever the ball goes.
        let ran = covered(loose), at = along(ran)
        return .path { spot in time(ran + max(0, at.distance(to: spot) - reach)) - loose }
    }

    /// How long the fumbler needs before he goes after his own loose ball, and where he starts.
    ///
    /// He feels the ball leave his hands the way the intended receiver sees a pass picked off in front of
    /// him: the interception return's sight time for a player at the ball, and its awareness term. What
    /// else holds him back comes from the play. A passer stripped before the sack was secured is still
    /// being taken down until it is. A runner who lost the ball with nobody touching him was not going
    /// down, so he brakes from full speed first, as the receiver has to stop his route. The tacklers'
    /// times and every player's time to secure the ball, which uses his awareness and hands, are unchanged.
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
        if let trailing = pass.oppositeEdge { duels.append((trailing.blockerID, trailing.rusherID)) }
        if let trailing = pass.oppositeInterior { duels.append((trailing.blockerID, trailing.rusherID)) }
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

    /// Speed the player already has toward this point, including a moving ball's next spot.
    private static func speed(toward spot: FieldPoint, from origin: FieldPoint, velocity: FieldPoint) -> Double {
        let distance = origin.distance(to: spot)
        guard distance > 0 else { return 0 }
        return max(0, ((spot.depth - origin.depth) * velocity.depth
                     + (spot.width - origin.width) * velocity.width) / distance)
    }

    private static func pocketApproach(of player: Athlete, from origin: FieldPoint, velocity: FieldPoint,
                                       delay: Double, pace: Double) -> Approach {
        .path { spot in
            let entry = speed(toward: spot, from: origin, velocity: velocity)
            return delay + RushApproach.time(toCover: origin.distance(to: spot) - reach, from: entry, player) * pace
        }
    }

    private static func blockPursuit(of player: Athlete, at block: RushProximity.BlockDrive.Motion,
                                     passer: FieldPoint, ball: FieldPoint, elapsed: Double, turn: Double,
                                     pace: Double) -> Approach {
        let distance = block.point.distance(to: passer)
        let depth = distance > 0 ? (passer.depth - block.point.depth) / distance : -1
        let width = distance > 0 ? (passer.width - block.point.width) / distance : 0
        // His body is between the rusher and the passer. A ball behind him costs a turn.
        var origin = FieldPoint(depth: block.point.depth + depth * reach, width: block.point.width + width * reach)
        var velocity = block.velocity
        let back = (ball.depth - origin.depth) * depth + (ball.width - origin.width) * width > 0
        let wait = back ? turn : 0
        let pursuit = max(0, elapsed - wait) / pace
        let gap = origin.distance(to: ball)
        if pursuit > 0, gap > reach {
            let entry = speed(toward: ball, from: origin, velocity: velocity)
            let distance = min(gap - reach, RushApproach.covered(pursuit, from: entry, player))
            let toward = FieldPoint(depth: (ball.depth - origin.depth) / gap, width: (ball.width - origin.width) / gap)
            origin.depth += toward.depth * distance
            origin.width += toward.width * distance
            let running = distance < gap - reach ? min(RushApproach.topSpeed(player), entry + pursuit * RushApproach.acceleration(player)) : 0
            velocity = FieldPoint(depth: toward.depth * running, width: toward.width * running)
        }
        return pocketApproach(of: player, from: origin, velocity: velocity, delay: max(0, wait - elapsed), pace: pace)
    }

    private static func addPocket(_ event: PlayEvent, group: Formation, facts: PassContactFacts, forcer: Athlete,
                                  tacklers: [Athlete], draws: Draws, assuming a: Assumptions, place: (Int) -> Double,
                                  turn: (Int) -> Double, run: (Double, Athlete) -> Double,
                                  add: (Athlete?, Bool, Role, Double) -> Void,
                                  locate: (Athlete?, Bool, Role, Approach, FieldPoint) -> Void) {
        guard let pass = event.pass, let strip = sackStrip(event, facts: facts, forcer: forcer, draws: draws, assuming: a)?.strip
        else { return }
        let depth = Double(abs(event.yards))
        let missedPickup = pass.pickup.flatMap { $0.madeContact ? nil : $0.playerID }

        let duels = Self.duels(event)
        let ball = contact(event, facts: facts)

        for rush in facts.rushes {
            let rusher = rush.rusher
            let remaining = rush.contact - strip
            let atContact = tacklers.contains { $0.id == rusher.id }
            let cleared = atContact || remaining <= rush.lastStep
            let blockers = duels.filter { $0.rusher == rusher.id }.compactMap { duel in
                group.offense.first { $0.id == duel.blocker && $0.id != missedPickup }
            }
            if let pocket = facts.sackPocket, let lane = rush.block, let drive = lane.drive, !blockers.isEmpty {
                let release = max(0.65, lane.free)
                let positionTime = min(strip, release)
                let blockerSide = group.offense.indices.first { slot in
                    (2...6).contains(slot) && slot != 4 && blockers.contains { $0.id == group.offense[slot].id }
                }.map { $0 < 4 ? -1.0 : 1.0 }
                let rusherSide = group.defense.firstIndex { $0.id == rusher.id }.map { $0 < 2 ? 1.0 : -1.0 }
                if let motion = drive.motion(at: positionTime, passer: pocket, side: blockerSide ?? rusherSide ?? 1) {
                    if atContact || remaining <= 0 {
                        if !atContact { add(rusher, true, .arrived, 0) }
                    } else if cleared {
                        add(rusher, true, .cleared, remaining)
                    } else {
                        locate(rusher, true, .engagedRusher, pocketApproach(of: rusher, from: motion.point,
                               velocity: motion.velocity, delay: 0, pace: a.pace), ball)
                    }
                    let passer = FieldPoint(depth: -pocket.depth(at: positionTime), width: 0)
                    for blocker in blockers {
                        let pursuit = blockPursuit(of: blocker, at: motion, passer: passer, ball: ball,
                                                  elapsed: max(0, strip - release), turn: turn(blocker.id), pace: a.pace)
                        locate(blocker, false, cleared ? .beatenBlocker : .engagedBlocker, pursuit, ball)
                    }
                    continue
                }
            }
            // Older charts and assignments without a recorded drive still use the rush clocks.
            let arrival: Double
            if atContact || remaining <= 0 {
                arrival = 0
                if !atContact { add(rusher, true, .arrived, arrival) }
            } else if cleared {
                arrival = remaining
                add(rusher, true, .cleared, arrival)
            } else {
                let latest = min(remaining, run(depth, rusher))
                arrival = rush.lastStep + max(0, latest - rush.lastStep) * place(rusher.id)
                add(rusher, true, .engagedRusher, arrival)
            }
            // Everyone who blocked him was where he was when he got free, or still is.
            for blocker in blockers {
                let slower = RushApproach.topSpeed(rusher) / RushApproach.topSpeed(blocker)
                if cleared {
                    let trail = arrival + max(0, rush.lastStep - arrival) * place(rusher.id)
                    add(blocker, false, .beatenBlocker, trail * slower)
                } else {
                    add(blocker, false, .engagedBlocker, arrival * slower + turn(blocker.id))
                }
            }
        }

        // Players with a charted duel already entered the race. Place the rest in their pass-set slots.
        guard pass.screen == nil else { return }
        let set = facts.sackSetDepth ?? depth
        let front = min(set, PocketMovement.frontDepth(setDepth: set))
        let offensiveWidths = [-3.4, -1.65, 0.0, 1.65, 3.4]
        let defensiveWidths = [3.65, 1.3, -1.3, -3.65]
        for (slots, widths, unit, onDefense) in
            [(Array(2...6), offensiveWidths, group.offense, false), (Array(0...3), defensiveWidths, group.defense, true)] {
            for (slot, width) in zip(slots, widths) where unit.indices.contains(slot) {
                let player = unit[slot]
                guard player.id != missedPickup else { continue }
                let outside = slot == slots.first || slot == slots.last
                // The tackles set a yard deeper. A defender in the same lane is on the line side of his blocker.
                let behindLine = front + (outside ? 1 : 0) - (onDefense ? reach : 0)
                let origin = FieldPoint(depth: -behindLine, width: width)
                let delay = !onDefense && ball.depth < origin.depth ? turn(player.id) : 0
                locate(player, onDefense, onDefense ? .otherRusher : .otherBlocker, .run(from: origin, delay: delay), ball)
            }
        }
    }
}
