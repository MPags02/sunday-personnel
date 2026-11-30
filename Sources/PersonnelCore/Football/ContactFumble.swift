import Foundation

/// A defender dislodged a live ball. Charted pocket recoveries also record
/// where the quarterback lost it, who reached it and where the play ended.
public struct ContactFumble: Equatable, Codable {
    public let carrierID: Int
    public let forcedBy: Int?
    public let recoveredBy: Int
    public let lost: Bool
    public var pocket: PocketFumble? = nil

    static func resolve(_ event: PlayEvent, group: Formation, playoff: Bool, seed: UInt64) -> Self? {
        // Crossing either goal line can end the play before this contact.
        guard (1..<100).contains(event.spot + event.yards) else { return nil }
        let ball: Int?, first: Int?, partner: Int?, risk: Double
        switch event.kind {
        case .completion:
            ball = event.targetID
            first = event.tackle?.playerID
            partner = event.tackle?.assistID
            risk = 0.011
        case .sack:
            ball = event.passerID
            first = event.pass?.sackFinish?.firstID ?? event.defenderID
            partner = event.pass?.sackFinish?.tackleAssistID ?? event.pass?.sackFinish?.sharedID
            risk = 0.12
        case .scramble:
            ball = event.carrierID
            // A safety arriving in pursuit and a defender stopping the first cut
            // are recorded by separate paths in QuarterbackEscape.gain.
            first = event.pass?.scrambleTacklerID ?? event.tackle?.playerID
            partner = nil
            risk = 0.015
        default: return nil
        }
        guard let runner = group.offense.first(where: { $0.id == ball }),
              let defender = group.defense.first(where: { $0.id == first }) else { return nil }
        var draw = RandomSource(seed: seed ^ 0x6f2c1b4c3a9d8570)
        let leverage = (defender.skills.technique - runner.skills.hands) * 0.012
        guard draw.unit() < risk * min(1.65, max(0.55, 1 + leverage)) else { return nil }
        let helper = group.defense.first { $0.id == partner && $0.id != defender.id }
        if let pocket = PocketFumble.recover(event, group: group, runner: runner, forcer: defender,
                                             helper: helper, playoff: playoff, draw: &draw) { return pocket }
        let lost = draw.unit() < 0.52
        let recoverer = lost ? ((helper != nil && draw.unit() < 0.5 ? helper : nil) ?? defender) : runner
        return Self(carrierID: runner.id, forcedBy: defender.id, recoveredBy: recoverer.id, lost: lost)
    }
}

public struct ContactFumbleLine: Codable, Equatable {
    public var fumbles = 0, lost = 0, forced = 0, ownRecoveries = 0, opponentRecoveries = 0

    mutating func add(_ other: Self) {
        fumbles += other.fumbles
        lost += other.lost
        forced += other.forced
        ownRecoveries += other.ownRecoveries
        opponentRecoveries += other.opponentRecoveries
    }
}

extension GameRecord {
    mutating func record(_ fumble: ContactFumble) {
        players[fumble.carrierID, default: PlayerLine()].contactFumbles = players[fumble.carrierID]?.contactFumbles ?? ContactFumbleLine()
        players[fumble.carrierID]?.contactFumbles?.fumbles += 1
        if fumble.lost { players[fumble.carrierID]?.contactFumbles?.lost += 1 }
        if let forcer = fumble.forcedBy {
            players[forcer, default: PlayerLine()].contactFumbles = players[forcer]?.contactFumbles ?? ContactFumbleLine()
            players[forcer]?.contactFumbles?.forced += 1
        }
        players[fumble.recoveredBy, default: PlayerLine()].contactFumbles = players[fumble.recoveredBy]?.contactFumbles ?? ContactFumbleLine()
        if fumble.lost {
            players[fumble.recoveredBy]?.contactFumbles?.opponentRecoveries += 1
            players[fumble.recoveredBy]?.takeaways += 1
        } else {
            players[fumble.recoveredBy]?.contactFumbles?.ownRecoveries += 1
        }
    }
}
