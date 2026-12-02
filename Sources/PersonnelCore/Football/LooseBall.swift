import Foundation

/// Facts the pass resolver works out but the gamebook does not keep. They are only used to resolve a fumble.
struct PocketRush {
    let rusher: Athlete
    /// The step from threatening the throw to touching the passer, and when he would touch him.
    let lastStep, contact: Double
}

struct PassContactFacts {
    var rushes: [PocketRush] = []
    /// How far the receiver ran upfield after beating the first defender.
    var missedTackleGap: Int?
}

/// Who reaches a ball knocked loose by contact. Recovery ends the play at the contact spot.
///
/// A player can recover only if the play limits his distance or arrival time. No value here depends
/// on his team, only on what he was doing. Scrambles have only the passer and the recorded tackler,
/// because nothing places anyone else after the escape. Outside screens, no teammate of a receiver is
/// placed near the catch. Ball travel, balls out of bounds, return yards and end-zone recoveries are
/// not modeled, so this does not finish #35. Every time below is an assumption unless it says the
/// engine recorded it.
enum LooseBall {
    struct Assumptions {
        /// Random time to find and secure the ball.
        var spread = 0.75
        /// Scales the awareness and hands terms.
        var ratings = 1.0
        /// Extra delay for the carrier compared with the tacklers at the contact.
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
    }

    enum Role: String {
        case carrier, tackler, arrived, cleared, engagedRusher, engagedBlocker, beatenBlocker
        case otherRusher, otherBlocker, missedTackler, escort
    }

    struct Contender {
        let player: Athlete
        let defense: Bool
        let role: Role
        /// Time to reach the ball, including any turn or get-up time.
        let arrival: Double
    }

    /// Each draw belongs to one player and one purpose, so adding a player never changes another's draw.
    struct Draws {
        enum Purpose: UInt64 { case find = 1, place, turn, getUp, strip }
        let key: UInt64
        func unit(_ purpose: Purpose, _ id: Int = 0) -> Double {
            var source = RandomSource(seed: key ^ (UInt64(truncatingIfNeeded: id) &* 0xd6e8feb86659fd93)
                                        ^ (purpose.rawValue &* 0xa24baed4963ee407))
            return source.unit()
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

    static func contenders(_ event: PlayEvent, group: Formation, carrier: Athlete, tacklers: [Athlete], forcer: Athlete,
                           facts: PassContactFacts, draws: Draws, assuming a: Assumptions = Assumptions()) -> [Contender] {
        var pool = [Contender(player: carrier, defense: false, role: .carrier, arrival: a.carrierDelay)]
        pool += tacklers.map { Contender(player: $0, defense: true, role: .tackler, arrival: 0) }
        func add(_ player: Athlete?, defense: Bool, _ role: Role, _ arrival: Double) {
            guard let player, arrival.isFinite, !pool.contains(where: { $0.player.id == player.id }) else { return }
            pool.append(Contender(player: player, defense: defense, role: role, arrival: arrival))
        }
        func offense(_ id: Int?) -> Athlete? { group.offense.first { $0.id == id } }
        func defense(_ id: Int?) -> Athlete? { group.defense.first { $0.id == id } }
        func place(_ id: Int) -> Double { a.place ?? draws.unit(.place, id) }
        func drawn(_ range: ClosedRange<Double>, _ purpose: Draws.Purpose, _ id: Int) -> Double {
            range.lowerBound + (range.upperBound - range.lowerBound) * draws.unit(purpose, id)
        }
        func run(_ yards: Double, _ player: Athlete) -> Double { RushApproach.runTime(yards, player) * a.pace }

        switch event.kind {
        case .sack:
            addPocket(event, group: group, facts: facts, forcer: forcer, tacklers: tacklers, draws: draws, assuming: a,
                      place: place, turn: { drawn(a.turn, .turn, $0) }, run: run, add: add)
        case .completion:
            guard let pass = event.pass else { break }
            if let gap = facts.missedTackleGap, let missed = defense(pass.catchPursuit?.beatenDefenderID) {
                add(missed, defense: true, .missedTackler, run(Double(gap), missed) + drawn(a.getUp, .getUp, missed.id))
            }
            // His opponent made the tackle, so the escort was nearby. How near is weak evidence.
            if let block = pass.screenBlock, let air = pass.targetAirYards, let escort = offense(block.blockerID),
               tacklers.contains(where: { $0.id == block.defenderID }) {
                let farthest = Double(max(1, event.yards - air))
                add(escort, defense: false, .escort, run(farthest * place(escort.id), escort))
            }
        default:
            // A scramble keeps only the passer and the recorded tackler. Nothing places anyone else after the escape.
            break
        }
        return pool
    }

    private static func addPocket(_ event: PlayEvent, group: Formation, facts: PassContactFacts, forcer: Athlete,
                                  tacklers: [Athlete], draws: Draws, assuming a: Assumptions, place: (Int) -> Double,
                                  turn: (Int) -> Double, run: (Double, Athlete) -> Double,
                                  add: (Athlete?, Bool, Role, Double) -> Void) {
        guard let pass = event.pass, let finish = pass.sackFinish else { return }
        // The ball came out after the forcer arrived and before the passer was under control.
        let began = facts.rushes.first { $0.rusher.id == forcer.id }?.contact ?? finish.firstContact
        let strip = began + max(0, finish.securedAt - began) * (a.strip ?? draws.unit(.strip))
        let depth = Double(abs(event.yards))
        let missedPickup = pass.pickup.flatMap { $0.madeContact ? nil : $0.playerID }

        var duels: [(blocker: Int?, rusher: Int?)] = [(event.blockerID, event.rusherID)]
        if let other = pass.otherRush { duels.append((other.blockerID, other.rusherID)) }
        if let blitz = pass.blitz {
            if let displaced = blitz.displaced { duels.append((displaced.blockerID, displaced.rusherID)) }
            duels.append((blitz.blockerID, blitz.rusherID))
        }
        if let pickup = pass.pickup, pickup.madeContact { duels.append((pickup.playerID, pickup.opponentID)) }
        if let help = pass.interiorSupport { duels.append((help.helperID, help.rusherID)) }

        // Blocks release once the ball is loose, so nobody needs longer than a run from the line.
        for rush in facts.rushes {
            let rusher = rush.rusher
            let remaining = rush.contact - strip
            let atContact = tacklers.contains { $0.id == rusher.id }
            let cleared = atContact || remaining <= rush.lastStep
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
            for id in duels.filter({ $0.rusher == rusher.id }).compactMap(\.blocker) where id != missedPickup {
                guard let blocker = group.offense.first(where: { $0.id == id }) else { continue }
                let slower = RushApproach.topSpeed(rusher) / RushApproach.topSpeed(blocker)
                if cleared {
                    let trail = arrival + max(0, rush.lastStep - arrival) * place(rusher.id)
                    add(blocker, false, .beatenBlocker, trail * slower)
                } else {
                    add(blocker, false, .engagedBlocker, arrival * slower + turn(blocker.id))
                }
            }
        }

        // The other linemen's slots put them in the pocket. Their exact positions are not recorded.
        guard pass.screen == nil else { return }
        for (slots, unit, onDefense) in [(Array(2...6), group.offense, false), (Array(0...3), group.defense, true)] {
            for slot in slots where unit.indices.contains(slot) {
                let player = unit[slot]
                guard player.id != missedPickup else { continue }
                let outside = slot == slots.first || slot == slots.last
                let nearest = Passing.lastStep(lane: outside ? .edge : .interior, quarterback: group.passer)
                let reach = nearest + max(0, run(depth, player) - nearest) * place(player.id)
                add(player, onDefense, onDefense ? .otherRusher : .otherBlocker, reach + (onDefense ? 0 : turn(player.id)))
            }
        }
    }
}
