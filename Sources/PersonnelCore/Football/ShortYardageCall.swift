import Foundation

/// The offensive caller chooses a snap alignment after seeing the available
/// personnel and defensive front. The opponent's one has a separate goal-line call.
struct ShortYardageCall {
    let underCenter: Bool
    let passRate: Double

    init?(group: Formation, staff: StaffPlan, front: ShortYardageFront, down: Int, distance: Int, spot: Int,
          hurry: Double = 0, draw: Double) {
        guard (3...4).contains(down), (1...2).contains(distance), spot < 99 else { return nil }
        let lastDown = down == 4
        let oneYard = distance == 1
        let heavy = group.personnel.twoReceivers
        let alignment: Double
        if oneYard { alignment = heavy ? (lastDown ? 0.82 : 0.75) : (lastDown ? 0.59 : 0.47) }
        else { alignment = heavy ? (lastDown ? 0.37 : 0.39) : (lastDown ? 0.13 : 0.10) }

        let willingness = staff.sneakPreference ?? staff.aggression
        let sneakThreat = oneYard ? (willingness - 0.5) * 0.30 : 0
        let scheme = (0.58 - staff.offense.passRate) * 0.68
        // A hurry-up drive favors shotgun. A fourth-and-one sneak can still keep the drive alive.
        let hurryWeight = oneYard && lastDown ? 0.65 : 1.0
        underCenter = draw < min(0.97, max(0.005, (alignment + sneakThreat + scheme) * (1 - hurry * hurryWeight)))

        let base: Double
        if oneYard { base = underCenter ? 0.15 : (lastDown ? 0.53 : 0.38) }
        else { base = underCenter ? (lastDown ? 0.50 : 0.35) : (lastDown ? 0.86 : 0.67) }
        let qb = group.passer.skills, back = group.back.skills
        let carrier = (back.power + back.awareness - qb.technique - qb.awareness) * 0.0014
        let runningLane = (group.runBlock - group.pursuit) * 0.0045 + carrier
        let box = (front.pinched ? 0.035 : -0.025) + (group.personnel.nickel ? -0.022 : 0.020)
        let canUseFourth = !oneYard && !lastDown && spot >= 40 ? (staff.aggression - 0.5) * 0.085 : 0
        passRate = min(0.965, max(0.025, base + staff.offense.passRate - 0.58 + box - runningLane - canUseFourth))
    }

    static func hurry(quarter: Int, seconds: Int, margin: Int, timeouts: Int, withinKickRange: Bool) -> Double {
        guard quarter == 4, margin < 0 else { return 0 }
        let clock = seconds + 11 * timeouts + (seconds > 120 ? 15 : 0)
        let need = withinKickRange && margin >= -3 ? 0.50 : (margin < -8 ? 1.0 : 0.91)
        return need * exp(-Double(clock) / 180)
    }

    /// The caller can give the ball to the back from under center if the interior closes.
    static func sneakClearance(down: Int, leverage: Double, pinched: Bool) -> Double {
        let opening = (down == 4 ? 0.83 : 0.61) + leverage * 0.012 + (pinched ? -0.09 : 0.065)
        return min(1, max(0.15, opening))
    }
}
