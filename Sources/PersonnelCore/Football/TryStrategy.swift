import Foundation

/// The staff evaluates a kick and a try using the same remaining game and the current personnel.
enum TryStrategy {
    private static let maximumDrives = 24
    private static let maximumMargin = 8 * maximumDrives + 1

    /// The opponent receives next. After its drive, reverse the margin and value the other side's possession.
    /// Starting from league drive outcomes also lets a future touchdown include the conversion that fits that score.
    private static let winTable: [[Double]] = {
        let high = maximumMargin
        let terminal = (-high...high).map { $0 == 0 ? 0.5 : $0 > 0 ? 1.0 : 0.0 }
        var table = [terminal]
        for _ in 1...maximumDrives {
            let prior = table[table.count - 1]
            var row = terminal
            for margin in -high...high {
                func after(_ opponentPoints: Int) -> Double {
                    let next = min(high, max(-high, opponentPoints - margin))
                    return 1 - prior[next + high]
                }
                let six = after(6)
                let kick = six + 0.95 * (after(7) - six)
                let two = six + 0.48 * (after(8) - six)
                row[margin + high] = 0.624 * after(0) + 0.155 * after(3) + 0.221 * min(kick, two)
            }
            table.append(row)
        }
        return table
    }()

    static func goesForTwo(afterSix margin: Int, quarter: Int, seconds: Int, timeouts: Int, opponentTimeouts: Int,
                           aggression: Double, kickChance: Double, twoChance: Double, lastChance: Bool,
                           managementEdge: Double = 0) -> Bool {
        let disposition = 0.12 + 0.76 * min(1, max(0, aggression))
        if lastChance {
            if margin == -2 { return true }
            if margin == -1 { return twoChance - 0.5 * kickChance > 0.16 * (1 - disposition) }
            return false
        }

        let regulation = max(0, 4 - quarter) * 900 + seconds
        let closeOut = quarter == 4 && seconds < 180
        let savedClock = closeOut ? (margin < 0 ? timeouts - 1 : 1 - opponentTimeouts) * 12 : 0
        let clock = Double(max(0, regulation + savedClock))
        let mean = quarter > 4 ? 1 : min(Double(maximumDrives), clock / 166 + min(0.5, clock / 130))
        let variance = max(0.10, mean * 0.30)
        let spread = 3 * sqrt(variance)
        let low = max(0, Int(floor(mean - spread)))
        let high = min(maximumDrives, Int(ceil(mean + spread)))
        let onside = margin < 0 && closeOut ? max(0, (135 - Double(seconds)) / 135) * 0.08 : 0
        var mass = 0.0, before = 0.0, afterKick = 0.0, afterTwo = 0.0
        for count in low...high {
            let offset = Double(count) - mean
            let weight = exp(-0.5 * offset * offset / variance)
            let row = winTable[count]
            func win(_ extra: Int) -> Double {
                let lead = min(maximumMargin, max(-maximumMargin, margin + extra))
                return (1 - onside) * row[lead + maximumMargin] + onside * (1 - row[-lead + maximumMargin])
            }
            before += weight * win(0)
            afterKick += weight * win(1)
            afterTwo += weight * win(2)
            mass += weight
        }
        before /= mass
        afterKick /= mass
        afterTwo /= mass
        let kickGain = afterKick - before, twoGain = afterTwo - before
        let advantage = twoChance * twoGain - kickChance * kickGain
        let stakes = max(0.008, min(1, 4 * min((before + afterTwo) / 2, 1 - (before + afterTwo) / 2)))
        // Early in a game the score after many future possessions is uncertain even for an aggressive coach.
        let uncertainty = 0.00345 * (1.80 - 1.60 * disposition) * stakes * (1 + 0.0015 * clock)
        let varianceCost = sqrt(twoChance * (1 - twoChance)) * twoGain - sqrt(kickChance * (1 - kickChance)) * kickGain
        var caution = uncertainty + 0.24 * pow(1 - disposition, 1.8) * varianceCost
        // A traditional staff protects a dependable tie, or a path back on ordinary touchdowns and kicks.
        if margin < 0 && (-margin - 1).isMultiple(of: 7) {
            let touchdowns = (-margin - 1) / 7
            // A tying kick is especially valuable when the opponent has time for a normal answering drive.
            let replyTime = min(1, max(0, (clock - 120) / 180))
            let preference = touchdowns == 0 ? 0.10 + 0.26 * replyTime : 0.36
            caution += preference * (1 - disposition) * twoGain * (0.25 + 0.75 * min(1, clock / 600))
                * (1 + 0.4 * Double(max(0, touchdowns - 1)))
        }
        // With time for a reply, staffs usually kick to keep a field goal or touchdown from beating them.
        let protectedLead = margin + 1
        if protectedLead == 3 || protectedLead == 7 || protectedLead == 8 {
            let valueOfTyingScore = protectedLead == 3 ? 0.55 : 0.16
            caution += valueOfTyingScore * (1 - disposition) * twoGain * min(1, clock / 65)
        }
        // A sound game manager gives tradition less weight against the numbers (#489).
        return advantage > caution * (1 - managementEdge * 1.6)
    }
}

/// Saved at the try decision so staff film describes what the coach was attempting, even when it failed.
public struct TryCall: Codable, Equatable {
    public let afterSix: Int
    public let goForTwo: Bool
    public var emergencyKickerID: Int?

    public var purpose: String? {
        let margin = afterSix + (goForTwo ? 2 : 1)
        if margin == 0 { return "Tie the game" }
        if afterSix <= 0 && margin > 0 { return "Take the lead" }
        if margin == 3 { return "A field goal would tie" }
        if margin == 4 && afterSix <= 3 { return "Make them score a touchdown" }
        if margin == 7 && afterSix < 7 { return "A touchdown and kick would tie" }
        if margin == 8 && afterSix < 8 { return "Make them convert for two to tie" }
        if margin == -3 { return "Get within a field goal" }
        if margin == -6 && goForTwo { return "A touchdown would tie before the try" }
        if margin == -7 && !goForTwo { return "Stay a touchdown and kick away" }
        if margin < 0 && (-afterSix + 7) / 8 > (-margin + 7) / 8 {
            let scores = (-margin + 7) / 8
            return "Get within \(scores) \(scores == 1 ? "score" : "scores")"
        }
        return nil
    }
}
