import Foundation

/// The first rusher to come within 2.5 yards of the passer. Pressure charts count it when it happens
/// before the ball leaves, the sack or the scramble. A rusher still engaged can get there by driving his
/// blocker back into the pocket; one who beats his block threatens from 2.5 yards. Charts only: what the
/// passer and the coaches do still follows the first rusher to come free.
public struct ProximityPressure: Codable, Equatable {
    public let time: Double
    public let lane: RushLane
    public let rusherID: Int
}

/// When each lane's rusher first comes within reach of the passer.
struct RushProximity {
    static let reach = 2.5
    /// Yards a second an even block is driven toward the passer: the middle of the pocket-push range.
    static let pushPace = 1.2
    /// Rushers line up about a yard off the ball.
    static let stance = 1.0

    struct Lane {
        let lane: RushLane
        let rusherID: Int
        /// The lane's clock for coming free, before the earliest-threat floor.
        let free: Double
        let near: Double
        let order: Int
        /// Yards a second the engaged block moves toward the passer. Nil for a rusher no one blocked.
        var pace: Double? = nil
    }

    let lanes: [Lane]

    /// The engaged pair meets where the rusher's path to the passer's set point crosses the blocker's set
    /// depth: 1.5 yards inside, 2.5 at the tackle's vertical set. An inside pair then moves toward the passer and
    /// an edge pair around him on the rusher's arc, at a pace that the same rush-against-protection edge as the block duration speeds up or slows down, on the
    /// same duel sensitivity (#321).
    static func pace(protection: Double, rush: Double, draw: Double) -> Double {
        pushPace * exp((rush - protection) * Passing.duelSensitivity) * (2.0 / 3.0 + draw * 2.0 / 3.0)
    }

    static func pushed(lane: RushLane, width: Double, setDepth: Double, rusher: Athlete, pace: Double,
                       free: Double, passer: PocketMovement) -> Double? {
        let blockDepth = lane == .interior ? 1.5 : 2.5
        let path = hypot(width, setDepth + stance)
        guard setDepth > blockDepth, path > 0 else { return nil }
        let share = (blockDepth + stance) / (setDepth + stance)
        var x = width * (1 - share), y = blockDepth
        let step = 0.02
        // Each step the pair moves at most pace * step and the passer at most his top speed * step, so the gap can
        // close no faster than their sum. Once it cannot reach 2.5 yards before the rusher comes free, stop (same answer).
        let closing = pace + passer.maximumSpeed
        var time = 0.14 + RushApproach.runTime(path * share, rusher)
        while time < free {
            let gapX = -x, gapY = passer.depth(at: time) - y
            let gap = hypot(gapX, gapY)
            if gap <= reach { return time }
            if gap - reach > closing * (free - time + step) + 0.01 { return nil }
            let move = min(gap, pace * step)
            if lane == .interior {
                // An inside block is driven straight back into the pocket.
                x += gapX / gap * move
                y += gapY / gap * move
            } else if y < setDepth {
                // A tackle rides an engaged edge rusher around the passer's set point on his arc, at the block's
                // pace. The arc only closes on the passer if he moves into it: drifting back, or stepping up short.
                let arm = hypot(x, y - setDepth), turn = move / max(arm, 0.1)
                let outX = x * cos(turn) - (y - setDepth) * sin(turn)
                let outY = x * sin(turn) + (y - setDepth) * cos(turn)
                x = outX
                y = setDepth + outY
            } else {
                // Level with the set point, he has been run past and the block keeps going behind it.
                y += move
            }
            time += step
        }
        return nil
    }

    /// The first lane within reach. Ties go to the rusher who came free first, as the threat order does.
    var first: Lane? {
        lanes.min { ($0.near, $0.free, $0.order) < ($1.near, $1.free, $1.order) }
    }

    func near(_ rusherID: Int) -> Double? { lanes.first { $0.rusherID == rusherID }?.near }
    func pace(_ rusherID: Int) -> Double? { lanes.first { $0.rusherID == rusherID }?.pace }
}
