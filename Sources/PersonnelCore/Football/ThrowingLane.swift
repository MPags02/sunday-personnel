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
                           geometry: ThrowGeometry, catchSign: Double, flight: Double, release: Double, seed: UInt64) -> Touch? {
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
        var touched: [(rush: Rush, depth: Double, width: Double, margin: Double)] = []
        var standing: [Bystander] = []
        for rush in rushes {
            let jitter = draws.unit() - 0.5, handsDraw = draws.unit(), jump = draws.unit(), avoid = draws.unit()
            // Progress from the line toward the passer. A rusher still on his blocker is where the pass set met him:
            // a tackle's kick slide takes the edge rusher deeper than a guard's set takes the inside rusher.
            let edge = rush.lane == .edge
            let progress = min(0.85, max(0, release / max(0.1, rush.arrival)))
            let setPoint = (edge ? 1.0 : 0.5) + (edge ? 2.0 : 0.5) * min(1, release / 1.5)
            let depth = setPoint + max(0, setDepth - 1.3 - setPoint) * progress * progress
            let across = rush.alignment * (1 - 0.8 * progress * progress) + jitter * 1.2
            standing.append(Bystander(player: rush.rusher, spot: -depth, width: across, reaction: 0.65))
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
            let ballHeight = height(at: fraction, flight: flight)
            guard ballHeight < reach else { continue }
            // A passer who sees the hands can change his arm angle or slide to a new lane.
            let sees = 0.25 + (qb.skills.awareness - 65) * 0.006 + (qb.skills.technique - 65) * 0.004
            guard avoid >= min(0.7, max(0, sees)) else { continue }
            touched.append((rush, depth, across, reach - ballHeight))
        }
        // The rusher nearer the passer touches it first.
        guard let first = touched.max(by: { $0.depth < $1.depth }) else { return nil }
        return Touch(rush: first.rush, spot: -first.depth, width: first.width, margin: first.margin,
                     others: standing.filter { $0.player.id != first.rush.rusher.id })
    }

    /// A defender who could go after the deflected ball, where he stood as it was touched.
    struct Bystander {
        let player: Athlete
        /// Yards beyond the line and across the field.
        let spot, width: Double
        /// Seconds before he picks up the ball in the air.
        let reaction: Double
    }

    struct Touch {
        let rush: Rush
        let spot, width: Double
        /// How far below the top of his reach the ball passed. A ball barely reached comes off his fingertips.
        let margin: Double
        let others: [Bystander]
    }

    /// The deflected ball either falls dead or carries on in the air. A ball barely reached glances off the
    /// fingertips with most of its speed and climbs on downfield; one met squarely by the hands is knocked to the
    /// ground, only now and then popping straight up. A defender secures it only if he picks it up, gets under it
    /// before it lands and holds on.
    static func secure(_ touch: Touch, underneath: Athlete?, flight: Double, seed: UInt64) -> Athlete? {
        var ball = RandomSource(seed: seed ^ 0x6f0c2e9b8d1735a3)
        let kind = ball.unit(), hangDraw = ball.unit(), carryDraw = ball.unit(), spread = ball.unit() - 0.5
        let lbAcross = ball.unit(), lbDepth = ball.unit()
        // Only a touch within a hand's length of the top of his reach is a glance.
        let fingertip = touch.margin < 0.2
        let hang: Double, carry: Double
        if fingertip {
            // A firm throw keeps going; a soft one rises more than it travels.
            hang = 0.45 + 0.85 * hangDraw
            carry = (2 + 5 * carryDraw) * min(1.3, 0.55 / max(0.25, flight))
        } else {
            guard kind < 0.12 else { return nil }
            hang = 0.30 + 0.40 * hangDraw
            carry = 1.2 * carryDraw - 0.4
        }
        let landing = (spot: touch.spot + carry, width: touch.width + spread * 2.4)
        // The batter faces the passer, often still tied up with his blocker, and has to turn to find a ball
        // going on behind him.
        var chasers = [Bystander(player: touch.rush.rusher, spot: touch.spot, width: touch.width, reaction: 0.55)] + touch.others
        if let underneath, underneath.id != touch.rush.rusher.id {
            // The hook defender reads the passer from about five yards off the ball.
            chasers.append(Bystander(player: underneath, spot: 3.5 + 2.5 * lbDepth,
                                     width: touch.width + (lbAcross - 0.5) * 7, reaction: 0.30))
        }
        let arrivals = chasers.map { chaser -> (Bystander, Double) in
            let pace = max(4.5, 6.4 + (chaser.player.skills.speed - 65) * 0.05)
            let distance = hypot(landing.spot - chaser.spot, landing.width - chaser.width)
            // He starts from a stop, so the first yards take longer than his top speed suggests.
            let run = max(0, distance - 0.9)
            return (chaser, chaser.reaction + (run > 0 ? 0.25 : 0) + run / pace)
        }
        guard let first = arrivals.min(by: { $0.1 < $1.1 }), first.1 < hang else { return nil }
        // A defender who just gets there has to lunge for it.
        let room = min(1, (hang - first.1) / 0.4)
        let secure = 0.18 + 0.30 * room + (first.0.player.skills.hands - 55) * 0.007
        return ball.unit() < min(0.8, max(0.05, secure)) ? first.0.player : nil
    }
}
