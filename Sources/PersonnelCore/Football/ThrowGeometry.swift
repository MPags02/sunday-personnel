import Foundation

struct ThrowGeometry {
    let depthBehindLine: Double
    let lateralDistance: Double
    let airYards: Int

    var length: Double { hypot(Double(airYards) + depthBehindLine, lateralDistance) }

    /// Ordinary pocket throws. Vary the receiver's landmark within his alignment and the QB's set point.
    /// `ownGoal` is the distance from the line of scrimmage back to the passer's own goal line, when the snap is near it.
    /// `threeStep` is a quick-game drop: he sets no deeper than a three-step set.
    static func pocket(airYards: Int, alignment: ReceiverAlignment, releaseTime: Double, seed: UInt64,
                       ownGoal: Int? = nil, threeStep: Bool = false) -> Self {
        var draw = RandomSource(seed: seed ^ 0x948b21d0773)
        var depth = max(1, usualSet(releaseTime: releaseTime) + (draw.unit() + draw.unit() - 1) * 2.5)
        if threeStep { depth = min(depth, threeStepSet) }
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
        max(threeStepSet, Double(ownGoal) - 2)
    }

    static let threeStepSet = 5.0

    /// The average set point of a drop timed to this release.
    static func usualSet(releaseTime: Double) -> Double { 7.2 + (releaseTime - 2.2) * 0.60 }

    /// A quick-game route is timed to a three-step drop, so the ball can leave as much sooner
    /// as the shorter drop takes less time than the usual one.
    static func threeStepWindow(_ window: Double, quarterback qb: Athlete) -> Double {
        let usual = usualSet(releaseTime: Passing.releaseTime(qb, window: window))
        return window - max(0, PocketMovement.dropTime(depth: usual) - PocketMovement.dropTime(depth: threeStepSet))
    }

    /// A small error in direction displaces the ball farther on a longer throw.
    /// The angle and catchable window are simulation parameters fitted against targeted passes.
    /// `elements` scales it for the stadium's air (#438): below one under a roof, above one in the open.
    func angularScatter(technique: Double, elements: Double = 1) -> Double {
        max(0.030, 0.050 - (technique - 70) * 0.00023) * elements
    }

    func placementFactor(technique: Double, elements: Double = 1) -> Double {
        let distance = length
        let scatter = angularScatter(technique: technique, elements: elements)
        let reach = 1.10 / (sqrt(2) * scatter)
        let inReach = min(1, erf(reach / max(1, distance)) / erf(reach / 10))
        let exposure = 0.52 + 0.24 * max(0, min(1, (distance - 17) / 17))
        return 1 - exposure * (1 - inReach)
    }
}
