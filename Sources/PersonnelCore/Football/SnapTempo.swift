import Foundation

/// How fast an offense gets from one whistle to the next snap while the game clock runs.
///
/// The play clock gives every offense 40 seconds from the whistle. A huddling offense uses most of it. An offense
/// that skips the huddle gets to the line and snaps well before it runs out. Each play caller has his own taste for
/// tempo, and the score and time left push every caller toward it or away from it: a club chasing points late hurries,
/// a club protecting a lead takes its time. Measured on 2023-25 NFL play-by-play (#294).
struct SnapTempo {
    /// The caller's taste for snapping without a huddle, 0 (always huddles) to 1. Unknown counts as average.
    let preference: Double?

    /// The share of snaps a caller runs without a huddle in a close game outside the final minutes. Most callers
    /// huddle almost every time. A few build their offense on tempo and skip the huddle on most snaps.
    var neutralShare: Double {
        let taste = min(1, max(0, preference ?? 0.5))
        let steps: [(Double, Double)] = [(0, 0.005), (0.05, 0.012), (0.1, 0.022), (0.25, 0.042), (0.5, 0.063),
                                          (0.75, 0.109), (0.9, 0.245), (0.95, 0.31), (0.99, 0.6), (1, 0.8)]
        for (low, high) in zip(steps, steps.dropFirst()) where taste <= high.0 {
            return low.1 + (high.1 - low.1) * (taste - low.0) / (high.0 - low.0)
        }
        return steps.last!.1
    }

    /// Minutes of game left, counting a regular overtime period by its own clock.
    static func minutesLeft(quarter: Int, seconds: Int) -> Double {
        Double((quarter <= 4 ? (4 - quarter) * 900 : 0) + seconds) / 60
    }

    /// The share of snaps this caller runs without a huddle in the current game state. `margin` is the offense's lead.
    func noHuddleShare(quarter: Int, seconds: Int, margin: Int) -> Double {
        var share = neutralShare
        if margin > 0 && quarter >= 3 {
            // A lead in the second half is worth protecting: the offense slows down and lets the clock run.
            share *= margin >= 9 ? 0.5 : 0.8
            if quarter >= 4 && seconds <= 600 { share *= 0.5 }
        }
        // A club behind needs its scores before time runs out. The fewer minutes it has for each score it needs,
        // the more often it skips the huddle, whatever its usual taste.
        var urgency = 0.0
        if margin < 0 {
            let scoresNeeded = Double((-margin + 7) / 8)
            let minutesPerScore = Self.minutesLeft(quarter: quarter, seconds: seconds) / scoresNeeded
            urgency = 0.7 * min(1, Foundation.exp(-(minutesPerScore - 1.5) / 3.5))
        }
        return 1 - (1 - share) * (1 - urgency)
    }

    /// Seconds from the whistle to the next snap. `draw` is uniform in 0..<1. A huddle takes most of the play clock.
    /// Without one the offense is set in about two thirds of the time. A long gain means a longer walk to the new
    /// line, which a huddle partly hides. A sack leaves the passer to get up and the unit to regroup.
    static func secondsToSnap(noHuddle: Bool, draw: Double, yards: Int, sack: Bool, quarter: Int, margin: Int) -> Int {
        var gap: Int
        if noHuddle {
            gap = 18 + Int(draw * 11)
            gap += min(8, max(0, yards - 15) / 3)
        } else {
            gap = 28 + Int(draw * 10)
            gap += min(5, max(0, yards - 20) / 5)
            // A huddling offense ahead in the second half uses the whole play clock; one well behind gets out sooner.
            if quarter >= 3 && margin > 0 { gap += margin >= 9 && quarter >= 4 ? 2 : 1 }
            if quarter >= 4 && margin <= -9 { gap -= 1 }
        }
        if sack { gap += 2 }
        return gap
    }

    /// After a carrier goes out of bounds outside the final minutes, the clock waits for the ready signal and then runs
    /// to the snap at the offense's usual pace.
    static let readySignalAfterSideline = 3
}
