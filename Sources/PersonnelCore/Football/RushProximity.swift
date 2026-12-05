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
        var block: BlockDrive? = nil
    }

    let lanes: [Lane]

    static func blockDepth(_ lane: RushLane) -> Double { lane == .interior ? 1.5 : 2.5 }

    /// The path a rusher shares with his blocker from their meeting point until the block ends.
    /// Depths in this path are positive behind the line from the passer's point of view.
    struct BlockDrive {
        let initialWidth, initialDepth: Double
        let meetWidth, meetDepth, meetTime, approachYards: Double
        let pace: Double

        private let step = 0.02
        static let getOff = 0.14

        private func advance(x: inout Double, y: inout Double, gapX: Double, gapY: Double,
                             gap: Double, seconds: Double) {
            guard gap > 0 else { return }
            let move = min(gap, pace * seconds)
            x += gapX / gap * move
            y += gapY / gap * move
        }

        func pressureTime(before free: Double, passer: PocketMovement) -> Double? {
            var x = meetWidth, y = meetDepth, time = meetTime
            while time < free {
                let gapX = -x, gapY = passer.depth(at: time) - y
                let gap = hypot(gapX, gapY)
                if gap <= RushProximity.reach { return time }
                advance(x: &x, y: &y, gapX: gapX, gapY: gapY, gap: gap, seconds: step)
                time += step
            }
            return nil
        }

        func position(at moment: Double, passer: PocketMovement, rusher: Athlete, side: Double) -> FieldPoint {
            var x = meetWidth, y = meetDepth, time = meetTime
            if moment < meetTime {
                let fraction = min(1, RushApproach.runDistance(moment - Self.getOff, rusher) / approachYards)
                x = initialWidth + (meetWidth - initialWidth) * fraction
                y = initialDepth + (meetDepth - initialDepth) * fraction
            }
            while time < moment {
                let gapX = -x, gapY = passer.depth(at: time) - y
                let seconds = min(step, moment - time)
                advance(x: &x, y: &y, gapX: gapX, gapY: gapY, gap: hypot(gapX, gapY), seconds: seconds)
                time += seconds
            }
            return FieldPoint(depth: -y, width: side * x)
        }
    }

    /// Find the meeting point on the rusher's path to the set point, using the same block drive for
    /// proximity pressure and for the pair's position if a loose ball interrupts the play.
    static func blockDrive(lane: RushLane, width: Double, setDepth: Double, rusher: Athlete, protection: Double,
                           rush: Double, draw: Double, alignmentDepth: Double = stance) -> BlockDrive? {
        let depth = blockDepth(lane)
        let path = hypot(width, setDepth + alignmentDepth)
        guard setDepth > depth, path > 0 else { return nil }
        let share = (depth + alignmentDepth) / (setDepth + alignmentDepth)
        let yards = path * share
        let pace = pushPace * exp((rush - protection) * 0.013) * (2.0 / 3.0 + draw * 2.0 / 3.0)
        return BlockDrive(initialWidth: width, initialDepth: -alignmentDepth, meetWidth: width * (1 - share), meetDepth: depth,
                          meetTime: BlockDrive.getOff + RushApproach.runTime(yards, rusher), approachYards: yards, pace: pace)
    }

    static func pushed(lane: RushLane, width: Double, setDepth: Double, rusher: Athlete, protection: Double,
                       rush: Double, free: Double, passer: PocketMovement, draw: Double) -> Double? {
        blockDrive(lane: lane, width: width, setDepth: setDepth, rusher: rusher, protection: protection, rush: rush, draw: draw)?
            .pressureTime(before: free, passer: passer)
    }

    /// The first lane within reach. Ties go to the rusher who came free first, as the threat order does.
    var first: Lane? {
        lanes.min { ($0.near, $0.free, $0.order) < ($1.near, $1.free, $1.order) }
    }

    func near(_ rusherID: Int) -> Double? { lanes.first { $0.rusherID == rusherID }?.near }
}
