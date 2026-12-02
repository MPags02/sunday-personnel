import Foundation

struct ThrowGeometry {
    let depthBehindLine: Double
    let lateralDistance: Double
    let airYards: Int

    var length: Double { hypot(Double(airYards) + depthBehindLine, lateralDistance) }

    /// Ordinary pocket throws. Vary the receiver's landmark within his alignment and the QB's set point.
    /// `ownGoal` is the distance from the line of scrimmage back to the passer's own goal line, when the snap is near it.
    static func pocket(airYards: Int, alignment: ReceiverAlignment, releaseTime: Double, seed: UInt64,
                       ownGoal: Int? = nil) -> Self {
        var draw = RandomSource(seed: seed ^ 0x948b21d0773)
        var depth = max(1, 7.2 + (releaseTime - 2.2) * 0.60 + (draw.unit() + draw.unit() - 1) * 2.5)
        if let ownGoal {
            depth = min(depth, backedUpSet(ownGoal: ownGoal))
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

    /// Backed up, the passer shortens his drop to keep his set point at least two yards in front of his goal line.
    /// Inside his own seven he can't, and takes a three-step set at five yards.
    static func backedUpSet(ownGoal: Int) -> Double {
        max(5, Double(ownGoal) - 2)
    }

    /// A small error in direction displaces the ball farther on a longer throw.
    /// The angle and catchable window are simulation parameters fitted against targeted passes.
    func angularScatter(technique: Double) -> Double {
        max(0.030, 0.050 - (technique - 70) * 0.00023)
    }

    func placementFactor(technique: Double) -> Double {
        let distance = length
        let scatter = angularScatter(technique: technique)
        let reach = 1.10 / (sqrt(2) * scatter)
        let inReach = min(1, erf(reach / max(1, distance)) / erf(reach / 10))
        let exposure = 0.52 + 0.24 * max(0, min(1, (distance - 17) / 17))
        return 1 - exposure * (1 - inReach)
    }
}
