import Foundation

/// Where the passer is when a sack ends. He finishes his drop, keeps moving in the pocket
/// while he holds the ball, and runs for the open lane once he sees the rush.
/// Depths are yards behind the line of scrimmage.
struct PocketMovement {
    let setDepth: Double
    let dropTime: Double
    /// Yards per second toward his own goal line while he waits after the drop. Negative is climbing.
    let holdRate: Double
    /// When he starts away from the rush. A passer who never saw it is still in his pocket when hit.
    let reactAt: Double?
    let runRate: Double

    /// `interiorFirst` is the lane of the first threat, so the escape lane is the other one.
    init(setDepth: Double, release: Double, pressure: Double, interiorFirst: Bool, sawPressure: Bool,
         quarterback qb: Athlete, seed: UInt64) {
        var feel = RandomSource(seed: seed ^ 0x6d1f0c3b9a52e847)
        self.setDepth = setDepth
        // A five-step drop to seven yards takes about a second and a half.
        dropTime = min(release, 0.45 + setDepth * 0.14)
        if interiorFirst {
            // A push up the middle collapses the front of the pocket into him.
            holdRate = 0.8 + feel.unit() * 0.8
        } else {
            // With the edge rush bending around him he can step up. His feel for the pocket decides whether he does.
            let climbs = feel.unit() < chance(0.60 + (qb.skills.awareness - 65) * 0.012)
            holdRate = climbs ? -(0.9 + feel.unit() * 0.9) : 0.3 + feel.unit() * 0.7
        }
        reactAt = sawPressure ? pressure + 0.15 : nil
        // He steps up through the inside lane away from an edge rush. Circling an inside rush
        // gives ground at least as fast as the push did.
        let running = max(3.5, 5.3 + (qb.skills.speed - 70) * 0.060)
        runRate = interiorFirst ? max(holdRate, running * 0.30) : -running * 0.48
    }

    /// Forward progress: a passer still moving forward falls through part of the wrap,
    /// while one moving backward is marked where the first rusher reached him.
    func depth(contact: Double, secured: Double) -> Double {
        let forwardAtContact = (reactAt.map { $0 < contact } ?? false) ? runRate < 0 : holdRate < 0 && contact > dropTime
        return depth(at: forwardAtContact ? contact + max(0, secured - contact) * 0.5 : contact)
    }

    func depth(at time: Double) -> Double {
        let runFrom = min(reactAt ?? .infinity, time)
        var depth = setDepth * min(1, runFrom / dropTime)
        let held = max(0, runFrom - dropTime)
        if holdRate < 0 {
            // The pocket's front is the line's backs. He climbs at most a few yards inside it.
            let front = min(depth, max(2.0, setDepth - 3.4))
            depth = max(front, depth + holdRate * held)
        } else {
            depth += holdRate * held
        }
        depth += runRate * max(0, time - runFrom)
        return max(0, depth)
    }
}
