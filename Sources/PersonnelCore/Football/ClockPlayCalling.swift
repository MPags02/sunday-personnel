import Foundation

extension StaffPlan {
    func passCallRate(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int,
                      trailingTimeouts: Int) -> Double {
        let base = offense.passRate + (down >= 3 && distance >= 4 ? 0.24 : 0) - (distance <= 2 ? 0.18 : 0)
        if quarter >= 5 { return base + (seconds <= 120 && margin < 0 ? 0.21 : 0) }
        guard quarter >= 3 && margin != 0 else { return base }

        // The chasing team's timeouts stretch the clock on either side of possession.
        let remaining = Double(seconds + (quarter == 3 ? 900 : 0) + 12 * trailingTimeouts)
        let multipleScores = abs(margin) > 8
        let response = 0.93 + 0.10 * ((adaptation ?? 0.5) - 0.5)
        if margin < 0 {
            let urgency = exp(-remaining / (multipleScores ? 770 : 230))
            return base + (1 - base) * response * urgency
        }

        // With the lead, converting third and long can keep the opponent off the field.
        let conversion = down >= 3 && distance >= 4 ? 0.52 : 1.0
        let urgency = exp(-remaining / (multipleScores ? 650 : 285))
        return base * (1 - conversion * response * urgency)
    }
}
