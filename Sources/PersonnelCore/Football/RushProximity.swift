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
        var drive: BlockDrive? = nil
    }

    let lanes: [Lane]

    /// The engaged pair meets where the rusher's path to the passer's set point crosses the blocker's set
    /// depth: 1.5 yards inside, 2.5 at the tackle's vertical set. An inside pair then moves toward the passer and
    /// an edge pair around him on the rusher's arc, at a pace that the same rush-against-protection edge as the block duration speeds up or slows down, on the
    /// same duel sensitivity (#321).
    static func pace(protection: Double, rush: Double, draw: Double) -> Double {
        pushPace * exp((rush - protection) * Passing.duelSensitivity) * (2.0 / 3.0 + draw * 2.0 / 3.0)
    }

    struct BlockDrive {
        private struct Track {
            var time, width, depth: Double
            var acrossSpeed = 0.0
            var depthSpeed = 0.0
        }

        struct Motion {
            let point, velocity: FieldPoint
        }

        private let lane: RushLane
        private let setDepth, pace: Double
        private let meeting: Track

        init?(lane: RushLane, width: Double, setDepth: Double, rusher: Athlete, pace: Double) {
            let blockDepth = lane == .interior ? 1.5 : 2.5
            let path = hypot(width, setDepth + RushProximity.stance)
            guard setDepth > blockDepth, path > 0 else { return nil }
            let share = (blockDepth + RushProximity.stance) / (setDepth + RushProximity.stance)
            self.lane = lane
            self.setDepth = setDepth
            self.pace = pace
            meeting = Track(time: 0.14 + RushApproach.runTime(path * share, rusher),
                            width: width * (1 - share), depth: blockDepth)
        }

        func pressureTime(before free: Double, passer: PocketMovement) -> Double? {
            guard let sample = trace(until: free, passer: passer, stopsAtPressure: true),
                  sample.time < free else { return nil }
            return sample.time
        }

        /// Position and velocity of the engaged pair, reflected to the rusher's actual side of the pocket.
        func motion(at time: Double, passer: PocketMovement, side: Double) -> Motion? {
            guard time >= meeting.time,
                  let sample = trace(until: time, passer: passer, stopsAtPressure: false) else { return nil }
            return Motion(point: FieldPoint(depth: -sample.depth, width: side * sample.width),
                          velocity: FieldPoint(depth: -sample.depthSpeed, width: side * sample.acrossSpeed))
        }

        private func trace(until end: Double, passer: PocketMovement, stopsAtPressure: Bool) -> Track? {
            let interval = 0.02
            let closing = stopsAtPressure ? pace + passer.maximumSpeed : nil
            var sample = meeting
            while sample.time < end {
                let gapX = -sample.width, gapY = passer.depth(at: sample.time) - sample.depth
                let gap = hypot(gapX, gapY)
                if let closing {
                    if gap <= RushProximity.reach { return sample }
                    // Neither player's speed can close this gap before the block ends.
                    if gap - RushProximity.reach > closing * (end - sample.time + interval) + 0.01 { return nil }
                }
                // The pressure clock uses 20 ms samples. A strip can occur between them.
                let step = min(interval, end - sample.time)
                let move = min(gap, pace * step)
                let prior = sample
                if lane == .interior {
                    // The pair can reach the quarterback before the strip. Its position stops at contact.
                    if gap > 0 {
                        sample.width += gapX / gap * move
                        sample.depth += gapY / gap * move
                    }
                } else if sample.depth < setDepth {
                    // A tackle rides the edge rusher around the set point on his arc.
                    let arm = hypot(sample.width, sample.depth - setDepth), turn = move / max(arm, 0.1)
                    let outX = sample.width * cos(turn) - (sample.depth - setDepth) * sin(turn)
                    let outY = sample.width * sin(turn) + (sample.depth - setDepth) * cos(turn)
                    sample.width = outX
                    sample.depth = setDepth + outY
                } else {
                    sample.depth += move
                }
                if !stopsAtPressure {
                    sample.acrossSpeed = (sample.width - prior.width) / step
                    sample.depthSpeed = (sample.depth - prior.depth) / step
                }
                sample.time += step
            }
            return sample
        }
    }

    static func pushed(lane: RushLane, width: Double, setDepth: Double, rusher: Athlete, pace: Double,
                       free: Double, passer: PocketMovement) -> Double? {
        BlockDrive(lane: lane, width: width, setDepth: setDepth, rusher: rusher, pace: pace)?
            .pressureTime(before: free, passer: passer)
    }

    /// The first lane within reach. Ties go to the rusher who came free first, as the threat order does.
    var first: Lane? {
        lanes.min { ($0.near, $0.free, $0.order) < ($1.near, $1.free, $1.order) }
    }

    func near(_ rusherID: Int) -> Double? { lanes.first { $0.rusherID == rusherID }?.near }
    func pace(_ rusherID: Int) -> Double? { lanes.first { $0.rusherID == rusherID }?.pace }
}
