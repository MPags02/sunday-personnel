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
    /// The deepest he gives ground by choice with his own goal line behind him: a yard in front of it, or his
    /// set point when the drop already took him past that. Only a push up the middle carries him deeper.
    let backstop: Double?
    let pushed: Bool

    /// `interiorFirst` is the lane of the first threat, so the escape lane is the other one.
    /// `ownGoal` is the distance from the line of scrimmage back to his own goal line.
    init(setDepth: Double, release: Double, pressure: Double, interiorFirst: Bool, sawPressure: Bool,
         quarterback qb: Athlete, seed: UInt64, ownGoal: Int? = nil) {
        backstop = ownGoal.map { max(setDepth, Double($0) - 1) }
        pushed = interiorFirst
        var feel = RandomSource(seed: seed ^ 0x6d1f0c3b9a52e847)
        self.setDepth = setDepth
        dropTime = min(release, Self.dropTime(depth: setDepth))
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

    /// A five-step drop to seven yards takes about a second and a half.
    static func dropTime(depth: Double) -> Double { 0.45 + depth * 0.14 }

    /// The inside pass set forms the front of the pocket.
    static func frontDepth(setDepth: Double) -> Double { max(2.0, setDepth - 3.4) }

    /// Forward progress: a passer still moving forward falls through part of the wrap,
    /// while one moving backward is marked where the first rusher reached him.
    func depth(contact: Double, secured: Double) -> Double {
        let forwardAtContact = (reactAt.map { $0 < contact } ?? false) ? runRate < 0 : holdRate < 0 && contact > dropTime
        return depth(at: forwardAtContact ? contact + max(0, secured - contact) * 0.5 : contact)
    }

    /// A rusher threatens from 2.5 yards off the passer's set point: an edge rusher from outside it, an
    /// inside rusher from in front of it. His last step would reach the set point. A passer who has stepped
    /// up or given ground since is somewhere else, so the rusher closes on where the passer is while the
    /// passer keeps moving. A passer climbing into an inside rusher meets him sooner.
    /// `covered` is how far he has run toward the passer a given time after his threat.
    func contact(lane: RushLane, threat: Double, covered: (Double) -> Double) -> Double {
        let radius = 2.5
        func gap(_ time: Double) -> Double {
            let forward = setDepth - depth(at: time)
            let distance = lane == .edge ? hypot(radius, forward) : abs(radius - forward)
            return distance - covered(time - threat)
        }
        // The rusher covers ground faster than the passer, so the gap closes within a few seconds.
        var low = threat, high = threat
        while gap(high) > 0 && high < threat + 4 { low = high; high += 0.05 }
        for _ in 0..<30 {
            let middle = (low + high) / 2
            if gap(middle) > 0 { low = middle } else { high = middle }
        }
        return high
    }

    /// A rusher who would cover the 2.5 yards to a passer standing still in `lastStep` seconds at an even pace.
    func contact(lane: RushLane, threat: Double, lastStep: Double) -> Double {
        contact(lane: lane, threat: threat) { 2.5 * $0 / lastStep }
    }

    /// The fastest the passer's depth can change, in yards a second, at any point of his drop, hold or run.
    var maximumSpeed: Double {
        max(dropTime > 0 ? abs(setDepth) / dropTime : .infinity, abs(holdRate), abs(runRate))
    }

    func depth(at time: Double) -> Double {
        let runFrom = min(reactAt ?? .infinity, time)
        var depth = setDepth * min(1, runFrom / dropTime)
        let held = max(0, runFrom - dropTime)
        if holdRate < 0 {
            // The pocket's front is the line's backs. He climbs at most a few yards inside it.
            let front = min(depth, Self.frontDepth(setDepth: setDepth))
            depth = max(front, depth + holdRate * held)
        } else {
            depth += holdRate * held
        }
        depth += runRate * max(0, time - runFrom)
        if let backstop, depth > backstop {
            // He will not drift or circle back into his own end zone. A collapsing pocket still moves him, more slowly.
            depth = backstop + (pushed ? (depth - backstop) * 0.5 : 0)
        }
        return max(0, depth)
    }
}

/// A passer who slips the first rusher still has to reach the line. The rusher who held
/// the escape lane can come off his block and run him down behind it.
struct EscapePursuit {
    let pursuer: Athlete
    /// When the pursuer reaches him, and how far behind the line he is then.
    let contact, depth: Double
    /// When he came off his block.
    let freeAt: Double
    /// Yards per second toward the line while he runs.
    let forwardSpeed: Double

    /// `start` is when he clears the first rusher at `depth`; the pursuer comes free at `freeAt`.
    static func chase(lane: RushLane, quarterback qb: Athlete, start: Double, depth: Double,
                      pursuer: Athlete, freeAt: Double) -> Self? {
        // Through the middle he runs almost straight at the line. Around an edge most of his first steps go sideways.
        let forward = RushApproach.topSpeed(qb) * (lane == .interior ? 0.85 : 0.60)
        let toLine = depth / forward
        let head = max(0, freeAt - start)
        guard head < toLine else { return nil }
        // The pursuer turns off his block an arm's length from the lane the passer went through, and runs him
        // down from a standing start at his own rate of acceleration.
        let gap = 1.5 + forward * head
        func behind(_ running: Double) -> Double { gap + forward * running - RushApproach.covered(running, from: 0, pursuer) }
        let latest = toLine - head
        guard latest > 0, behind(latest) <= 0 else { return nil }
        var low = 0.0, high = latest
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if behind(middle) > 0 { low = middle } else { high = middle }
        }
        let caught = head + high
        return Self(pursuer: pursuer, contact: start + caught, depth: max(0, depth - forward * caught),
                    freeAt: freeAt, forwardSpeed: forward)
    }

    /// He is still running forward, so he falls through part of the wrap.
    func spot(secured: Double) -> Double {
        max(0, depth - forwardSpeed * max(0, secured - contact) * 0.5)
    }
}
