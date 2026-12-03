import Foundation

/// A pass touched by a front rusher in the throwing lane (#126). The ball is resolved twice: first the touch,
/// then whether anyone secures the deflected ball before it hits the ground.
public struct LineDeflection: Codable, Equatable {
    public var batterID: Int
    public var lane: RushLane
    /// Yards beyond the line of scrimmage where the ball was touched. Negative is behind the line.
    public var spot: Double
    /// Yards across the field from the snap, on the passing team's left when negative.
    public var width: Double
    /// The defender who secured the deflected ball in the air. Nil when it fell dead.
    public var catcherID: Int?
}

/// The two front rushers, each with the blocker on him, as the pass leaves.
struct ThrowingLaneFront {
    var edge: (rusher: Athlete, blocker: Athlete)
    var inside: (rusher: Athlete, blocker: Athlete)
    /// -1 when both rushers line up on the passing team's left, +1 on its right.
    var rushSide: Double
    var insideOverCenter: Bool
    /// The receivers split to the passing team's left, and the back, whose side is drawn on each play.
    var leftReceivers: Set<Int> = []
    var backID: Int?

    /// The side of the field the ball is going to, by the same rule the catch point uses.
    func sign(of receiver: Athlete, seed: UInt64) -> Double {
        var path = RandomSource(seed: seed ^ 0x7b61d082c61b528f)
        return (receiver.id == backID ? path.unit() < 0.5 : leftReceivers.contains(receiver.id)) ? -1 : 1
    }
}

enum ThrowingLane {
    /// Gravity in yards per second squared.
    static let gravity = 10.7
    /// An overhand release is about seven and a half feet off the ground.
    static let releaseHeight = 2.5
    static let catchHeight = 1.3

    struct Rush {
        let rusher, blocker: Athlete
        let lane: RushLane
        /// When this rusher would reach the passer if the ball stayed in.
        let arrival: Double
        /// Where he lined up across the field.
        let alignment: Double
    }

    /// Height of the ball above the ground at a fraction of its trip from the passer's hand to the catch point.
    static func height(at fraction: Double, flight: Double) -> Double {
        releaseHeight * (1 - fraction) + catchHeight * fraction + 0.5 * gravity * flight * flight * fraction * (1 - fraction)
    }

    /// How high a rusher's hands get when he stops rushing and reads the throw.
    static func standingReach(_ rusher: Athlete) -> Double {
        switch rusher.position {
        case .dt: return 2.82
        case .edge: return 2.78
        case .lb: return 2.70
        default: return 2.62
        }
    }

    /// A rusher at the line who reads the throw can get his hands into its path, unless the throw clears them,
    /// passes outside his reach, or his blocker keeps his hands down. Returns the first rusher the ball reaches.
    static func deflection(front: ThrowingLaneFront, edgeArrival: Double, insideArrival: Double?, quarterback qb: Athlete,
                           geometry: ThrowGeometry, catchSign: Double, flight: Double, release: Double, seed: UInt64) -> (rush: Rush, spot: Double, width: Double)? {
        var draws = RandomSource(seed: seed ^ 0x3a6d1c55e7b40f29)
        var rushes = [Rush(rusher: front.edge.rusher, blocker: front.edge.blocker, lane: .edge, arrival: edgeArrival,
                           alignment: front.rushSide * (2.9 + 2.4 * draws.unit()))]
        if let insideArrival {
            let base = front.insideOverCenter ? 0 : front.rushSide * 1.3
            rushes.append(Rush(rusher: front.inside.rusher, blocker: front.inside.blocker, lane: .interior, arrival: insideArrival,
                               alignment: base + (draws.unit() - 0.5) * 1.4))
        }
        let setDepth = geometry.depthBehindLine
        let air = Double(geometry.airYards)
        var touched: [(rush: Rush, spot: Double, width: Double)] = []
        for rush in rushes {
            let jitter = draws.unit() - 0.5, handsDraw = draws.unit(), jump = draws.unit(), avoid = draws.unit()
            // Progress from the line toward the passer. A rusher still on his blocker is where the pass set met him:
            // a tackle's kick slide takes the edge rusher deeper than a guard's set takes the inside rusher.
            let edge = rush.lane == .edge
            let progress = min(0.85, max(0, release / max(0.1, rush.arrival)))
            let setPoint = (edge ? 1.0 : 0.5) + (edge ? 2.0 : 0.5) * min(1, release / 1.5)
            let depth = setPoint + max(0, setDepth - 1.3 - setPoint) * progress * progress
            let across = rush.alignment * (1 - 0.8 * progress * progress) + jitter * 1.2
            // The ball must still be on its way when it reaches his depth.
            let total = setDepth + air
            guard total > 0 else { continue }
            let fraction = (setDepth - depth) / total
            guard fraction > 0, fraction < 1 else { continue }
            let ballAcross = catchSign * geometry.lateralDistance * fraction
            guard abs(ballAcross - across) < 0.85 else { continue }
            let engaged = release < rush.arrival - 0.5
            let skills = rush.rusher.skills, blocker = rush.blocker.skills
            // An engaged rusher has to read the throw and get free hands. His blocker can keep them down. An edge
            // rusher bending around the tackle is turned toward the passer's back shoulder, not facing the throw.
            let handsUp = engaged
                ? (edge ? 0.10 : 0.22) + (skills.awareness - 65) * 0.006 + (skills.technique - 65) * 0.002
                    - (blocker.technique - 65) * 0.004 - (blocker.awareness - 65) * 0.002
                : (edge ? 0.25 : 0.35) + (skills.awareness - 65) * 0.003
            guard handsUp > 0, handsDraw < min(0.8, handsUp) else { continue }
            let reach = standingReach(rush.rusher) + (engaged ? 0.10 + 0.25 * jump : 0.15 + 0.40 * jump)
                + (skills.technique - 65) * 0.003
            guard height(at: fraction, flight: flight) < reach else { continue }
            // A passer who sees the hands can change his arm angle or slide to a new lane.
            let sees = 0.25 + (qb.skills.awareness - 65) * 0.006 + (qb.skills.technique - 65) * 0.004
            guard avoid >= min(0.7, max(0, sees)) else { continue }
            touched.append((rush, depth, across))
        }
        // The rusher nearer the passer touches it first.
        return touched.max { $0.spot < $1.spot }.map { ($0.rush, -$0.spot, $0.width) }
    }

    /// The deflected ball pops up or falls. A defender near the touch can secure it before it hits the ground.
    static func secure(batter: Athlete, nearby: [Athlete], spot: Double, seed: UInt64) -> Athlete? {
        var ball = RandomSource(seed: seed ^ 0x6f0c2e9b8d1735a3)
        guard ball.unit() < 0.22 else { return nil }
        // The batter is under his own deflection most often; a teammate nearby has to react to it.
        let pick = ball.unit(), grip = ball.unit()
        let candidates: [(Athlete, Double)] = [(batter, 0.62)] + nearby.prefix(2).map { ($0, 0.19) }
        var cumulative = 0.0
        for (player, share) in candidates {
            cumulative += share
            if pick < cumulative {
                let secure = 0.30 + (player.skills.hands - 55) * 0.006
                return grip < min(0.7, max(0.08, secure)) ? player : nil
            }
        }
        return nil
    }
}
