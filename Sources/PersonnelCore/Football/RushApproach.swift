import Foundation

enum RushApproach {
    /// Fastest direct trip from the defender's alignment to the edge of this pocket.
    static func firstApproach(width: Double, depth: Double, rusher: Athlete, seed: UInt64,
                              alignmentDepth: Double? = nil) -> Double {
        var step = RandomSource(seed: seed ^ 0xfd2cd2907eb28a16)
        let stance = 0.6 + step.unit() * 0.9
        let distance = max(0, hypot(width, depth + (alignmentDepth ?? stance)) - 2.5)
        let getOff = max(0.04, 0.14 + (step.unit() - 0.5) * 0.13 - (rusher.skills.awareness - 70) * 0.001)
        let acceleration = max(3.1, 4.75 + (rusher.skills.power - 65) * 0.027 + (step.unit() - 0.5) * 1.5)
        let topSpeed = max(4.4, 6.7 + (rusher.skills.speed - 70) * 0.045)
        let acceleratingDistance = topSpeed * topSpeed / (2 * acceleration)
        if distance <= acceleratingDistance { return getOff + sqrt(2 * distance / acceleration) }
        return getOff + topSpeed / acceleration + (distance - acceleratingDistance) / topSpeed
    }
}
