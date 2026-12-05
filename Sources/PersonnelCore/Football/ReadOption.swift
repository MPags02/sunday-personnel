import Foundation

/// The end is unblocked at the mesh. A scraping linebacker can take the quarterback
/// even when he correctly pulls against an end who follows the back.
public struct ReadOption: Codable, Equatable {
    public enum Edge: String, Codable { case crash = "Chased the back", contain = "Stayed outside" }
    public let quarterbackID, backID, edgeID: Int
    public let edge: Edge
    public let kept, late: Bool
    public let scrapeID: Int?
    public internal(set) var firstContact: RunRead.Contact?
    public internal(set) var slid = false
    public var correct: Bool { kept == (edge == .crash) }

    static func callShare(quarterback: Athlete, back: Athlete, plan: StaffPlan, edge: Athlete? = nil) -> Double {
        guard quarterback.position == .qb, back.position == .rb else { return 0 }
        let mobility = min(1, max(0, (quarterback.skills.speed - 62) / 30))
        let scheme: Double
        switch plan.offense {
        case .zone: scheme = 0.58
        case .spread: scheme = 0.52
        case .quick: scheme = 0.31
        case .protected: scheme = 0.14
        }
        let backFit = min(1.12, max(0.65, 0.90 + (back.skills.awareness + back.skills.speed - 140) / 190))
        // An unscouted opponent uses a neutral tendency in season-long projections.
        let edgeTendency = edge?.style.vertical ?? 0.5
        let fit = backFit * (1.12 - edgeTendency * 0.26) * (0.85 + 0.15 * (plan.offensiveFamiliarity ?? 1))
        return scheme * mobility * mobility * fit
    }

    init(group: Formation, offense: StaffPlan, defense: StaffPlan, safetyDown: Bool, priorKeeps: Int, draw: inout RandomSource) {
        let quarterback = group.passer, end = group.edge
        let backer = group.defense[end.id == group.defense[0].id ? 4 : 5]
        quarterbackID = quarterback.id
        backID = group.back.id
        edgeID = end.id
        let respectKeep = min(0.20, Double(priorKeeps) * 0.06) * (defense.defensiveAdaptation ?? 0.5)
        let outside = 0.23 + end.style.vertical * 0.52 + respectKeep + (safetyDown ? 0.04 : 0)
        edge = draw.unit() < outside ? .contain : .crash
        let exchange = (defense.defense == .disguise ? 0.30 : 0.10)
            + (backer.skills.awareness - 65) * 0.004 + respectKeep + (safetyDown ? 0.12 : 0)
        scrapeID = edge == .crash && draw.unit() < chance(exchange) ? backer.id : nil
        let disguise = defense.defense == .disguise ? 0.06 : 0
        let familiarity = offense.offensiveFamiliarity ?? 1
        let processing = (quarterback.skills.awareness - 65) * 0.005
        late = draw.unit() < min(0.42, max(0.04, 0.20 - processing + disguise + (1 - familiarity) * 0.19))
        let recognized = draw.unit() < min(0.95, max(0.48, 0.79 + processing - disguise - (late ? 0.15 : 0)))
        kept = recognized ? edge == .crash : edge == .contain
    }

    var handoffLaneAdjustment: Double { (edge == .contain ? 0.055 : -0.20) - (late ? 0.13 : 0) }

    mutating func keeperYards(group: Formation, safetyDown: Bool, yardsToGoal: Int, toGo: Int, down: Int,
                              front: ShortYardageFront? = nil, draw: inout RandomSource) -> Int {
        let qb = group.passer
        let defender = edge == .contain ? group.edge : (scrapeID.flatMap { id in group.defense.first { $0.id == id } } ?? group.defense[9])
        let speed = qb.skills.speed - defender.skills.speed
        let blocked = (group.runBlock - group.pursuit) * 0.037
        let timing = late ? 2.8 : 0.0
        let lane: Double
        if edge == .contain { lane = -3.0 + draw.unit() * 6.0 }
        else if scrapeID != nil { lane = -1.2 + draw.unit() * 6.8 }
        else { lane = 3.4 + draw.unit() * 6.8 - (safetyDown ? 2.2 : 0) }
        let edgeSpace = front?.keeperSpace(against: edge, scraped: scrapeID != nil) ?? 0
        let contactDepth = lane + speed * 0.062 + blocked - timing + edgeSpace
        let beforeContact = FootballGame.roundedCarryYards(contactDepth, yardsToGoal: yardsToGoal)
        let safeGain = beforeContact - 1
        if beforeContact < yardsToGoal && safeGain >= 3 && (safeGain >= toGo || down <= 2) {
            let avoidHit = 0.32 + (qb.skills.awareness - 65) * 0.005 + (safeGain >= toGo ? 0.20 : 0)
            if draw.unit() < avoidHit { slid = true; return safeGain }
        }
        let tackleStrength = (defender.skills.power - 65) * 0.003
        let escapeChance = 0.20 + speed * 0.005 - tackleStrength - (late ? 0.065 : 0)
        let escaped = draw.unit() < min(0.45, max(0.045, escapeChance))
        if beforeContact < yardsToGoal { firstContact = RunRead.Contact(defenderID: defender.id, escaped: escaped) }
        let extra = escaped ? 2 + Int(pow(draw.unit(), 2) * (edge == .crash && scrapeID == nil ? 30 : 11)) : 0
        return max(-7, FootballGame.roundedCarryYards(contactDepth + Double(extra), yardsToGoal: yardsToGoal))
    }
}

public extension PlayEvent {
    var firstRunContact: RunRead.Contact? {
        sneak?.firstContact ?? runRead?.firstContact ?? readOption?.firstContact ?? receiverMotion?.firstContact
    }
}
