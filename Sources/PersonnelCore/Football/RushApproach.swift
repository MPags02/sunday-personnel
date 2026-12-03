import Foundation

enum RushApproach {
    static func topSpeed(_ player: Athlete) -> Double { max(4.4, 6.7 + (player.skills.speed - 70) * 0.045) }
    static func acceleration(_ player: Athlete) -> Double { max(3.1, 4.75 + (player.skills.power - 65) * 0.027) }

    /// Seconds for a rusher driving at the passer at full speed to stop, at the rate he speeds up.
    static func stopTime(_ player: Athlete) -> Double { topSpeed(player) / acceleration(player) }

    /// The same speed and average acceleration as a pass rusher, from a standing start with no random step.
    static func runTime(_ yards: Double, _ player: Athlete) -> Double {
        let distance = max(0, yards), topSpeed = topSpeed(player)
        let acceleration = Self.acceleration(player)
        let building = topSpeed * topSpeed / (2 * acceleration)
        if distance <= building { return sqrt(2 * distance / acceleration) }
        return topSpeed / acceleration + (distance - building) / topSpeed
    }

    /// How far `runTime` takes him in `seconds`. The inverse of `runTime`.
    static func runDistance(_ seconds: Double, _ player: Athlete) -> Double {
        let time = max(0, seconds), topSpeed = topSpeed(player)
        let acceleration = Self.acceleration(player)
        let building = topSpeed / acceleration
        if time <= building { return 0.5 * acceleration * time * time }
        return topSpeed * topSpeed / (2 * acceleration) + (time - building) * topSpeed
    }

    /// Fastest direct trip from the defender's alignment to the edge of this pocket.
    static func firstApproach(width: Double, depth: Double, rusher: Athlete, seed: UInt64,
                              alignmentDepth: Double? = nil) -> Double {
        var step = RandomSource(seed: seed ^ 0xfd2cd2907eb28a16)
        let stance = 0.6 + step.unit() * 0.9
        let distance = max(0, hypot(width, depth + (alignmentDepth ?? stance)) - 2.5)
        let getOff = max(0.04, 0.14 + (step.unit() - 0.5) * 0.13 - (rusher.skills.awareness - 70) * 0.001)
        let acceleration = max(3.1, 4.75 + (rusher.skills.power - 65) * 0.027 + (step.unit() - 0.5) * 1.5)
        let topSpeed = Self.topSpeed(rusher)
        let acceleratingDistance = topSpeed * topSpeed / (2 * acceleration)
        if distance <= acceleratingDistance { return getOff + sqrt(2 * distance / acceleration) }
        return getOff + topSpeed / acceleration + (distance - acceleratingDistance) / topSpeed
    }
}
