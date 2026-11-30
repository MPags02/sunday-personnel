import Foundation

enum EarlyDownPersonnel {
    static func applies(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int, spot: Int) -> Bool {
        quarter <= 3 && (quarter != 2 || seconds > 120) && abs(margin) <= 8
            && down <= 2 && distance >= 3 && spot < 80
    }

    static func nickelRate(base: Double, heavy: Bool, adaptation: Double) -> Double {
        // The DC can live with an outside linebacker on a slot receiver or leave a defensive back over the extra end.
        if heavy { return base * (0.79 - 0.15 * adaptation) }
        return base + (1 - base) * (0.68 + 0.26 * adaptation)
    }
}

public struct RunCheck: Codable, Equatable {
    public let blockerID, defenderID: Int
    public let sealedEdge: Bool

    static func call(group: Formation, safetyDown: Bool, staff: StaffPlan, draw: inout RandomSource) -> RunCheck? {
        guard group.personnel.twoTightEnds, group.personnel.nickel, !safetyDown, group.back.position == .rb,
              group.offense[9].position == .te, group.offense[10].position == .te,
              group.defense[6].position == .cb else { return nil }
        let end = group.offense[10], nickel = group.defense[6]
        let block = end.skills.power * 0.53 + end.skills.technique * 0.33 + end.skills.awareness * 0.14
        let fit = nickel.skills.power * 0.36 + nickel.skills.technique * 0.35 + nickel.skills.awareness * 0.29
        let inside = group.runBlock - group.pursuit
        let runner = group.back.skills.technique * 0.4 + group.back.skills.speed * 0.3 + group.back.skills.awareness * 0.3
        let opportunity = min(0.85, max(0.04, 0.50 + (block - fit) * 0.010 + inside * 0.012 + (runner - 65) * 0.008))
        let identified = min(1, max(0.30, 0.69 + (group.passer.skills.awareness - 65) * 0.013))
        let pairedCall = 0.62 + 0.36 * (staff.adaptation ?? 0.5)
        guard draw.unit() < opportunity * identified * pairedCall else { return nil }
        let sealed = draw.unit() < min(0.88, max(0.15, 0.57 + (block - fit) * 0.012))
        return RunCheck(blockerID: end.id, defenderID: nickel.id, sealedEdge: sealed)
    }

    var laneAdjustment: Double { sealedEdge ? 0.11 : -0.12 }
}
