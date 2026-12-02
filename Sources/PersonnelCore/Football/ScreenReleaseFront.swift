import Foundation

/// A front defender who read a back screen and retraced the released lineman. Older tape lacks it.
public struct ScreenRecovery: Codable, Equatable {
    public let rusherID: Int
    /// The center slid over before the defender shed the block.
    public let centerID: Int?
}

/// The defender across from an offensive lineman who releases downfield on a back screen.
struct ScreenReleaseFront {
    let rusher: Athlete
    let availableCenter: Athlete?
    /// Where he lines up, measured across the field from the ball.
    let startingWidth: Double
    /// The screen goes to the offense's left.
    let left: Bool

    private struct Movement {
        var x, y, vx, vy: Double

        /// `settle` brakes toward a fixed spot instead of running through it.
        mutating func step(dt: Double, towardX: Double, towardY: Double, speed: Double, acceleration: Double,
                           settle: Bool = false) {
            let dx = towardX - x, dy = towardY - y
            let distance = max(0.01, hypot(dx, dy))
            let pace = settle ? min(speed, sqrt(2 * max(0.1, acceleration) * distance)) : speed
            let changeX = pace * dx / distance - vx, changeY = pace * dy / distance - vy
            let fraction = min(1, acceleration * dt / max(0.01, hypot(changeX, changeY)))
            vx += fraction * changeX
            vy += fraction * changeY
            x += vx * dt
            y += vy * dt
        }
    }

    /// The original defender held the back after `soloYards`. The front defender takes that stop only
    /// if he reads the release, gets off any center who slides across, reaches the back first and
    /// wraps him. The stop can only come at or before the original spot.
    func reaches(_ back: Athlete, before original: Athlete, soloYards: Int, escort: Athlete,
                 geometry: ThrowGeometry, release: Double, flight: Double,
                 seed: UInt64) -> (yards: Int, chart: ScreenRecovery)? {
        guard geometry.airYards < 0, soloYards > 0 else { return nil }
        let side = left ? -1.0 : 1.0, catchWidth = geometry.lateralDistance * side
        var draw = RandomSource(seed: seed ^ 0xd75bd8091421)
        let linemanRelease = 0.48 + draw.unit() * 0.50
        let disguise = escort.skills.technique - rusher.skills.awareness
        let plant = max(0.25, 0.70 + disguise * 0.012 + (draw.unit() - 0.5) * 0.75)
        let committed = draw.unit() < min(0.76, max(0.18, 0.44 + disguise * 0.009))
        let read = (committed ? release + 0.12 : linemanRelease) + plant
        let pickupDraw = draw.unit(), shedDraw = draw.unit()
        var shed = 0.0
        var centerID: Int?
        if let center = availableCenter, abs(startingWidth) < 4 {
            let pickup = min(0.88, max(0.20, 0.64 + (center.skills.awareness - rusher.skills.awareness) * 0.009))
            if pickupDraw < pickup {
                centerID = center.id
                shed = max(0.25, 0.78 + (center.skills.technique - rusher.skills.technique) * 0.024 + (shedDraw - 0.5) * 0.65)
            }
        }
        let timeToCatch = release + flight - read - shed
        let rush = max(0, min(2, min(read, release + flight) - 0.25))
        // A successful slide keeps the rusher inside. He must regain his outside
        // shoulder after shedding the center before he can cross to the ball.
        var path = Movement(x: startingWidth - side * min(1.4, shed * 1.2),
                            y: -min(geometry.depthBehindLine - 0.8, 0.5 + rush * rush * 1.25),
                            vx: centerID == nil ? 0 : -side, vy: -min(2.5, max(0.6, rush * 1.6)))
        // Top speed is on the same scale as every other chaser after the catch.
        let speed = 8.4 + (rusher.skills.speed - 65) * 0.035
        let turn = 4.4 + (rusher.skills.speed - 65) * 0.033
        let laneWidth = side * (8.0 + 3.5 * draw.unit()), laneDepth = 1.0 + 2.4 * draw.unit()
        let step = 0.05
        var time = 0.0
        while time < timeToCatch {
            let dt = min(step, timeToCatch - time)
            // He works to a spot in the screen lane and settles there rather than overrunning it.
            path.step(dt: dt, towardX: laneWidth, towardY: laneDepth, speed: speed,
                      acceleration: !committed && time < 0.18 ? 0 : turn, settle: true)
            time += dt
        }

        let air = Double(geometry.airYards)
        let initialSpeed = 0.7 + draw.unit() * 1.5, acceleration = 2.9 + (back.skills.speed - 65) * 0.030
        let sideSpeed = 1.8 + draw.unit() * 2.4
        // The normal screen stop includes momentum through the primary defender's grip.
        let drive = 0.32 + 0.32 * draw.unit() + (back.skills.power - original.skills.technique) * 0.002
        let closing = initialSpeed + acceleration * drive
        let distanceBeforeGrip = max(0, Double(soloYards) - initialSpeed * drive)
        let firstGrip = (sqrt(closing * closing + 2 * acceleration * distanceBeforeGrip) - closing) / acceleration
        let outside = (path.x - catchWidth) * side > 0.5
        let cut = outside && hypot(path.x - catchWidth, path.y - air) < 6 && back.skills.awareness > 35 ? -side : side
        let response = max(0.10, 0.22 + (65 - rusher.skills.awareness) * 0.004) + max(0, -timeToCatch)
        let lead = 0.15 + min(0.18, max(0, (rusher.skills.awareness - 45) * 0.003))
        time = 0
        while time < firstGrip {
            let gain = initialSpeed * time + 0.5 * acceleration * time * time
            let nextX = catchWidth + cut * sideSpeed * (1 - exp(-time)), nextY = air + gain
            if (centerID == nil || time >= -timeToCatch) && hypot(path.x - nextX, path.y - nextY) <= 1.1 {
                let balance = (rusher.skills.technique + rusher.skills.power - back.skills.technique - back.skills.power) / 2
                guard draw.unit() < min(0.93, max(0.35, 0.76 + balance * 0.011)) else { return nil }
                let carry = max(0.16, drive + (original.skills.technique - rusher.skills.technique) * 0.009)
                let yards = Int((gain + (initialSpeed + acceleration * time) * carry).rounded())
                return (min(soloYards, yards), ScreenRecovery(rusherID: rusher.id, centerID: centerID))
            }
            path.step(dt: step, towardX: nextX + cut * sideSpeed * exp(-time) * lead,
                      towardY: nextY + (initialSpeed + acceleration * time) * lead,
                      speed: speed, acceleration: time < response ? 0 : turn)
            time += step
        }
        return nil
    }
}
