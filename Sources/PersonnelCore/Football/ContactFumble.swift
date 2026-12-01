import Foundation

/// Contact can knock the ball loose after the carrier secures it. The catch, sack or
/// scramble keeps its own yards and credits.
public struct ContactFumble: Codable, Equatable {
    public let carrierID: Int
    public let forcedBy: Int?
    public let recoveredBy: Int
    public let lost: Bool

    static func resolve(_ event: PlayEvent, group: Formation, seed: UInt64) -> Self? {
        // Reaching either goal line ends the play first. A declined hold was judged on the original result.
        guard event.points == 0, event.offensiveHolding == nil, event.pass?.scrambleSlide != true,
              (1..<100).contains(event.spot + event.yards) else { return nil }
        let carrierID: Int?, firstID: Int?, risk: Double
        var helperID: Int?, helperWork = 1.0
        switch event.kind {
        case .completion:
            (carrierID, firstID, risk) = (event.targetID, event.tackle?.playerID, 0.011)
            helperID = event.tackle?.assistID
        case .sack:
            let finish = event.pass?.sackFinish
            (carrierID, firstID, risk) = (event.passerID, finish?.firstID ?? event.defenderID, 0.12)
            helperID = finish?.tackleAssistID ?? finish?.sharedID
            // A second rusher without a share of the sack did less of the work at contact.
            if finish?.sharedID == nil { helperWork = 0.5 }
        case .scramble:
            // The pursuing safety and the defender at the first cut are recorded separately.
            (carrierID, firstID, risk) = (event.carrierID, event.pass?.scrambleTacklerID ?? event.tackle?.playerID, 0.015)
        default: return nil
        }
        guard let carrier = group.offense.first(where: { $0.id == carrierID }),
              let first = group.defense.first(where: { $0.id == firstID }) else { return nil }
        let helper = group.defense.first { $0.id == helperID && $0.id != first.id }
        var draw = RandomSource(seed: seed ^ 0x6f2c1b4c3a9d8570)
        let leverage = (first.skills.technique - carrier.skills.hands) * 0.012
        guard draw.unit() < risk * min(1.65, max(0.55, 1 + leverage)) else { return nil }
        var forcer = first
        if let helper {
            let share = helper.skills.technique * helperWork
            if draw.unit() * (first.skills.technique + share) < share { forcer = helper }
        }
        // Placeholder recovery until #35. Only the carrier and the recorded tacklers can recover, where
        // the contact happened. Equal reaction times are an assumption, not a measurement, and shifting
        // the tacklers by 0.1 seconds noticeably changes how many fumbles are lost. Nearby teammates,
        // ball travel and recovery returns are not modeled.
        func secured(_ player: Athlete) -> Double {
            0.30 + draw.unit() * 0.75 + (75 - player.skills.awareness) * 0.005 + (70 - player.skills.hands) * 0.003
        }
        var recoverer = carrier, best = secured(carrier)
        for player in [first, helper].compactMap({ $0 }) {
            let time = secured(player)
            if time < best { (recoverer, best) = (player, time) }
        }
        return Self(carrierID: carrier.id, forcedBy: forcer.id, recoveredBy: recoverer.id, lost: recoverer.id != carrier.id)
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

    var facts: [String] {
        var facts: [String] = []
        if fumbles > 0 { facts.append("\(fumbles) \(fumbles == 1 ? "fumble" : "fumbles") · \(lost) lost") }
        if forced > 0 { facts.append("\(forced) forced \(forced == 1 ? "fumble" : "fumbles")") }
        // Recoveries of the opponent's fumbles are already part of takeaways.
        if ownRecoveries > 0 { facts.append("\(ownRecoveries) own \(ownRecoveries == 1 ? "fumble" : "fumbles") recovered") }
        return facts
    }
}

extension GameRecord {
    mutating func record(_ fumble: ContactFumble) {
        func update(_ id: Int, _ change: (inout ContactFumbleLine) -> Void) {
            var line = players[id]?.contactFumbles ?? ContactFumbleLine()
            change(&line)
            players[id, default: PlayerLine()].contactFumbles = line
        }
        update(fumble.carrierID) {
            $0.fumbles += 1
            if fumble.lost { $0.lost += 1 }
        }
        if let forcer = fumble.forcedBy { update(forcer) { $0.forced += 1 } }
        update(fumble.recoveredBy) {
            if fumble.lost { $0.opponentRecoveries += 1 } else { $0.ownRecoveries += 1 }
        }
        if fumble.lost { players[fumble.recoveredBy, default: PlayerLine()].takeaways += 1 }
    }
}
