import Foundation

/// An under-center carry through one of the center's shoulders. A defender
/// who makes contact beyond the goal line receives no tackle attribution.
public struct QuarterbackSneak: Codable, Equatable {
    public let centerID, guardID, defenderID: Int
    public let firstContact: RunRead.Contact?

    static func eligible(down: Int, toGo: Int, yardsToGoal: Int) -> Bool {
        toGo == 1 && (down >= 3 || yardsToGoal == 1)
    }

    static func clockAllowsGoalRun(quarter: Int, seconds: Int, timeouts: Int, down: Int, playoff: Bool) -> Bool {
        let endOfHalf = quarter == 2 || quarter == 4 || (quarter == 5 && !playoff)
        return !endOfHalf || seconds > 20 || timeouts > 0 || down == 4
    }

    struct Gap {
        let center, guardPlayer, tackle, linebacker: Athlete
        let leverage: Double

        init(in group: Formation, left: Bool) {
            center = group.offense[4]
            guardPlayer = group.offense[left ? 3 : 5]
            tackle = group.defense[left ? 2 : 1]
            linebacker = group.defense[left ? 5 : 4]
            let drive = center.skills.power * 0.33 + center.skills.technique * 0.29
                + guardPlayer.skills.power * 0.24 + guardPlayer.skills.technique * 0.14
            let hold = tackle.skills.power * 0.48 + tackle.skills.technique * 0.27
                + linebacker.skills.power * 0.16 + linebacker.skills.awareness * 0.09
            leverage = drive - hold
        }
    }

    static func share(group: Formation, plan: StaffPlan, wear: Double, leverage: Double, pinched: Bool) -> Double {
        let qb = group.passer
        guard qb.position == .qb, group.offense[4].position == .c else { return 0 }
        let willingness = plan.sneakPreference ?? plan.aggression
        let back = group.back.skills
        let execution = (qb.skills.awareness - 65) * 0.0025 + (qb.skills.hands - 65) * 0.002
            + leverage * 0.0045 - (back.power - 65) * 0.003 - (pinched ? 0.045 : 0)
        return min(0.94, max(0, 0.03 + willingness * (0.15 + 0.85 * willingness) + execution - wear * 0.085))
    }

    static func run(group: Formation, gap: Gap, pinched: Bool, yardsToGoal: Int, draw: inout RandomSource)
        -> (evidence: Self, yards: Int) {
        let timing = (group.passer.skills.awareness - gap.linebacker.skills.awareness) * 0.009
        let push = 1.21 + gap.leverage * 0.029 + timing - (pinched ? 0.23 : 0) + (draw.unit() - 0.5) * 2.3
        let rounded = Int(push.rounded())
        // The QB's push is measured from the ball. A stop just short stays outside the end zone.
        let spot = push < Double(yardsToGoal) ? min(rounded, yardsToGoal - 1) : rounded
        let yards = max(-2, min(4, spot))
        let defender = yards <= 1 ? gap.tackle : gap.linebacker
        let contact = yards < yardsToGoal ? RunRead.Contact(defenderID: defender.id, escaped: false) : nil
        return (Self(centerID: gap.center.id, guardID: gap.guardPlayer.id, defenderID: gap.tackle.id,
                     firstContact: contact), yards)
    }
}
