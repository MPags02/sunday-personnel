import Foundation

/// A live defensive foul tied to the engagement that produced it (#338): a covering defender grabbing
/// a receiver who is beating him, a front defender holding a blocker on a run, or a rusher hitting the
/// passer as the ball leaves. The offense keeps whichever result is better. Older plays have none.
public struct DefensiveFoul: Codable, Equatable {
    public enum Kind: String, Codable {
        case holding = "Defensive holding"
        case illegalContact = "Illegal contact"
        case roughingThePasser = "Roughing the passer"
    }

    public let kind: Kind
    public let playerID: Int
    /// The receiver, blocker or passer he fouled.
    public let opponentID: Int?
    /// The offense kept the result of the play.
    public var declined: Bool

    /// Yards from the previous spot, before the half-the-distance limit.
    var yards: Int { kind == .roughingThePasser ? 15 : 5 }

    /// Typical awareness of a player on the field at each position, across seasoned careers (Dec 2026 engine).
    static func typicalAwareness(_ position: Position) -> Double {
        // Where starters sit once a career settles (third and fourth seasons of six careers, #581). The foul
        // models divide by the league average of their awareness term, so this table has to follow the ratings.
        switch position {
        case .qb: return 82
        case .rb: return 83
        case .ot: return 78
        case .og: return 79
        case .c: return 79
        case .wr: return 76
        case .te: return 79
        case .edge: return 78
        case .dt: return 77
        case .lb: return 80
        case .cb: return 77
        case .s: return 79
        case .k, .p: return 75
        }
    }

    /// Reads the charted engagements of a finished snap and decides whether one of them drew a flag.
    /// The draws come from their own stream, so a snap without a foul plays out exactly as before.
    static func resolve(on event: PlayEvent, offense: [Athlete], defense: [Athlete], seed: UInt64) -> DefensiveFoul? {
        var draw = RandomSource(seed: seed ^ 0x2545f4914f6cdd1d)
        func athlete(_ id: Int?, in unit: [Athlete]) -> Athlete? { id.flatMap { id in unit.first { $0.id == id } } }
        // Awareness stands in for discipline: a heady defender grabs less often. It is read against a typical
        // player on the field at his position, and the divisor keeps the league's on-field average at one.
        func discipline(_ player: Athlete) -> Double { exp((typicalAwareness(player.position) - player.skills.awareness) / 25) / 1.17 }

        if let pass = event.pass {
            // The rusher who arrived as the ball left can land a late hit. A sack is a legal tackle,
            // and a completion's late hit belongs to post-play enforcement that the engine lacks.
            if pass.releasedUnderPressure == true, [.incompletion, .interception].contains(event.kind),
               let rusher = athlete(event.rusherID, in: defense) {
                let closing = exp((rusher.skills.speed - 63) / 25)
                if draw.unit() < 0.03 * closing * discipline(rusher) {
                    return DefensiveFoul(kind: .roughingThePasser, playerID: rusher.id, opponentID: event.passerID, declined: false)
                }
            }
            // Each charted route matchup. A defender losing the route is the one who grabs, and
            // the longer the quarterback holds the ball the longer the hands stay on.
            var matchups = [(defender: Int, receiver: Int, beaten: Bool, weight: Double)]()
            if let defender = event.coverID, let receiver = event.firstReadID {
                matchups.append((defender, receiver, pass.separated, 1))
            }
            if let read = pass.secondRead { matchups.append((read.defenderID, read.receiverID, read.open == true, 0.5)) }
            if let outlet = pass.outletCoverage, let receiver = pass.target == .outlet ? event.targetID : nil {
                matchups.append((outlet.defenderID, receiver, outlet.open, 0.5))
            }
            let hold = min(1.6, max(0.6, pass.actionTime / 2.3))
            let press = event.coverage == .press
            for matchup in matchups {
                // A receiver who caught the ball was not being held through the catch.
                if event.kind == .completion && matchup.receiver == event.targetID { continue }
                guard let defender = athlete(matchup.defender, in: defense),
                      let receiver = athlete(matchup.receiver, in: offense) else { continue }
                let edge = (receiver.skills.speed + receiver.skills.technique - defender.skills.speed - defender.skills.technique) / 2
                let chance = 0.0032 * matchup.weight * (matchup.beaten ? 2 : 0.6) * exp(edge / 20)
                    * discipline(defender) * hold * (press ? 1.3 : 1)
                if draw.unit() < chance {
                    // Contact past the first five yards before the throw is holding; inside them it is illegal contact.
                    let contact = draw.unit() < (press ? 0.45 : 0.2)
                    return DefensiveFoul(kind: contact ? .illegalContact : .holding, playerID: defender.id,
                                         opponentID: receiver.id, declined: false)
                }
            }
            // The rest of the pattern is covered too, away from the quarterback's reads. Each remaining
            // receiver draws the nearest kind of defender left: corners on wideouts first, then safeties
            // and linebackers. Nobody charted who won those routes, so the matchup itself sets the odds.
            let charted = Set(matchups.flatMap { [$0.defender, $0.receiver] })
            func order(_ position: Position) -> Int { position == .wr || position == .cb ? 0 : position == .te || position == .s ? 1 : 2 }
            let receivers = offense.filter { [.wr, .te].contains($0.position) && !charted.contains($0.id) && $0.id != event.targetID }
                .sorted { (order($0.position), $0.id) < (order($1.position), $1.id) }
            let coverers = defense.filter { [.cb, .s, .lb].contains($0.position) && !charted.contains($0.id) && $0.id != event.rusherID }
                .sorted { (order($0.position), $0.id) < (order($1.position), $1.id) }
            for (receiver, defender) in zip(receivers, coverers) {
                let edge = (receiver.skills.speed + receiver.skills.technique - defender.skills.speed - defender.skills.technique) / 2
                let losing = 1.3 + 0.7 * tanh(edge / 12)
                // Officials follow the ball, so a grab away from the reads is seen less often.
                let chance = 0.0032 * 0.22 * losing * exp(edge / 20) * discipline(defender) * hold * (press ? 1.3 : 1)
                if draw.unit() < chance {
                    let contact = draw.unit() < (press ? 0.45 : 0.2)
                    return DefensiveFoul(kind: contact ? .illegalContact : .holding, playerID: defender.id,
                                         opponentID: receiver.id, declined: false)
                }
            }
            return nil
        }
        // On a handoff, a defender stuck on a block can grab the blocker to get off it.
        guard let blocks = event.runBlocks, !blocks.isEmpty else { return nil }
        let candidates = blocks.compactMap { block -> (Athlete, Int, Double)? in
            guard let defender = athlete(block.defenderID, in: defense) else { return nil }
            return (defender, block.blockerID, block.shedTenths == nil ? 2 : 1)
        }
        let total = candidates.reduce(0) { $0 + $1.2 }
        guard total > 0 else { return nil }
        var pick = draw.unit() * total
        guard let chosen = candidates.first(where: { pick -= $0.2; return pick < 0 }) ?? candidates.last else { return nil }
        guard draw.unit() < 0.0035 * discipline(chosen.0) else { return nil }
        return DefensiveFoul(kind: .holding, playerID: chosen.0.id, opponentID: chosen.1, declined: false)
    }
}
