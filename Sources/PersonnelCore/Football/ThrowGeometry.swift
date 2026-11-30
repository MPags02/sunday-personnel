import Foundation

struct ThrowGeometry {
    let depthBehindLine: Double
    let lateralDistance: Double
    let airYards: Int

    var length: Double { hypot(Double(airYards) + depthBehindLine, lateralDistance) }

    /// Ordinary pocket throws. Vary the receiver's landmark within his alignment and the QB's set point.
    static func pocket(airYards: Int, alignment: ReceiverAlignment, releaseTime: Double, seed: UInt64, widthFromCenter: Double? = nil) -> Self {
        var draw = RandomSource(seed: seed ^ 0x948b21d0773)
        let depth = max(1, 7.2 + (releaseTime - 2.2) * 0.60 + (draw.unit() + draw.unit() - 1) * 2.5)
        if let widthFromCenter {
            // Without a recorded hash, the release can be near either hash rather than always at midfield.
            let hash = (draw.unit() * 2 - 1) * 3.08
            let setPoint = hash + (draw.unit() * 2 - 1) * 1.25
            return Self(depthBehindLine: depth, lateralDistance: abs(widthFromCenter - setPoint), airYards: airYards)
        }
        let width: Double
        switch alignment {
        case .outside: width = 14.3 + 3.2 * max(0, min(1, Double(airYards - 12) / 12))
        case .slot: width = 8.3
        case .attached: width = airYards < 0 ? 8.7 : 6.8
        }
        let lateral = max(0.5, width + (draw.unit() + draw.unit() - 1) * (alignment == .outside ? 9 : 8))
        return Self(depthBehindLine: depth, lateralDistance: lateral, airYards: airYards)
    }

    /// A small error in direction displaces the ball farther on a longer throw.
    /// The angle and catchable window are simulation parameters fitted against targeted passes.
    func placementFactor(technique: Double) -> Double {
        let distance = length
        let scatter = max(0.030, 0.050 - (technique - 70) * 0.00023)
        let reach = 1.10 / (sqrt(2) * scatter)
        let inReach = min(1, erf(reach / max(1, distance)) / erf(reach / 10))
        let exposure = 0.52 + 0.24 * max(0, min(1, (distance - 17) / 17))
        return 1 - exposure * (1 - inReach)
    }
}
