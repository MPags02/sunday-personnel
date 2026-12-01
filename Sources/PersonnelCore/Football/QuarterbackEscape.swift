struct ScrambleSituation {
    let down, distance: Int
    let mustKeepGoing: Bool

    func slideSpot(before meeting: Int, goal: Int, quarterback: Athlete, defender: Athlete, seed: UInt64) -> Int? {
        // Give up a yard while the defender is still closing. A slide is dead inbounds.
        let spot = meeting - 1
        guard !mustKeepGoing, spot >= 3, meeting < goal, goal - spot > 2 else { return nil }
        let madeLine = spot >= distance
        if !madeLine && (down == 4 || (down == 3 && distance - spot <= 2)) { return nil }
        let situation = madeLine ? 0.47 : (down == 3 ? 0.10 : 0.32)
        let recognition = (quarterback.skills.awareness - 70) * 0.003
        let footrace = (quarterback.skills.speed - defender.skills.speed) * 0.002
        let roomToSettle = !madeLine && spot < 5 ? 0.60 : 1.0
        var choice = RandomSource(seed: seed ^ UInt64(truncatingIfNeeded: defender.id) &* 0xd6e8feb86659fd93)
        return choice.unit() < chance((situation + recognition - footrace) * roomToSettle) ? spot : nil
    }
}

/// The QB must clear the first defender before another rush lane closes.
struct QuarterbackEscape {
    let lane: RushLane
    let crossing: Double
    let room: Double
    let firstPursuit: Double

    init(interiorFirst: Bool, edge: Double, inside: Double, extra: Double, pressure: Double,
         matchup: PassMatchup, firstRusher: Athlete?) {
        lane = interiorFirst ? .edge : .interior
        let extraAcross = matchup.blitz?.lane == lane ? extra : .infinity
        let opposite = interiorFirst ? edge : inside
        room = min(opposite, extraAcross) - pressure
        let speed = matchup.quarterback.skills.speed
        // Climbing past a wide edge takes a shorter step than circling an interior rush.
        let travel = interiorFirst ? 0.52 : 0.43 - (matchup.edgeWidth - 0.5) * 0.23
        crossing = max(0.25, travel - (speed - 68) * 0.003)
        firstPursuit = firstRusher.map { $0.skills.speed * 0.58 + $0.skills.technique * 0.42 } ?? matchup.rush
    }

    var isOpen: Bool { room >= crossing }

    func clearsRush(qb: Athlete, sawPressure: Bool, draw: Double) -> Bool {
        let balance = (qb.skills.power - 68) * 0.002
        let advantage = (qb.skills.speed - firstPursuit) * 0.006
        let daylight = min(0.16, max(0, room - crossing) * 0.12)
        return isOpen && draw < chance((sawPressure ? 0.58 : 0.27) + advantage + balance + daylight)
    }

    func gain(qb: Athlete, cover: Athlete?, safety: Athlete?, shell: Coverage, distanceToGoal: Int,
              situation: ScrambleSituation? = nil, seed: UInt64, onFirstTackle: (Int) -> Void = { _ in }) -> (yards: Int, tackler: Int?, slid: Bool) {
        var draw = RandomSource(seed: seed ^ 0x2c1d9aa97d438a33)
        let cushion = shell == .quarters ? 3.1 : shell == .disguise ? 2.2 : 1.6
        let rally = cover.map { ($0.skills.awareness - 68) * 0.027 } ?? 0
        let first = max(1, Int((cushion + min(1.7, room) + draw.unit() * 5.2 - rally).rounded(.down)))
        let pursuit = cover?.skills.speed ?? firstPursuit
        let speedEdge = qb.skills.speed - pursuit
        let outside = lane == .edge ? 0.065 : 0.0
        guard draw.unit() < chance(0.28 + speedEdge * 0.005 + outside) else {
            // The underneath defender has closed the lane. Once the QB gains the edge,
            // that beaten defender is no longer a reason to give himself up.
            if let cover, let spot = situation?.slideSpot(before: first, goal: distanceToGoal, quarterback: qb, defender: cover, seed: seed) {
                return (spot, nil, true)
            }
            if first < distanceToGoal, let cover { onFirstTackle(cover.id) }
            return (min(distanceToGoal, first), nil, false)
        }
        let stride = draw.unit()
        let openGain = first + 2 + Int(stride * stride * max(9, 21 + speedEdge * 0.14))
        let freeRun = draw.unit() < chance(0.075 + speedEdge * 0.003)
            ? openGain + draw.integer(8...38) : openGain
        guard let safety, safety.id != cover?.id else { return (min(distanceToGoal, freeRun), nil, false) }
        // The high safety reads the keeper, drives downhill and meets him upfield.
        let downhill = (safety.skills.awareness - 68) * 0.065 + (safety.skills.speed - qb.skills.speed) * 0.055
        let depth = shell == .quarters ? 13 : shell == .disguise ? 15 : 17
        let meeting = max(first + 1, depth + Int((draw.unit() * 6 - 2 - downhill).rounded()))
        guard meeting < min(freeRun, distanceToGoal) else { return (min(distanceToGoal, freeRun), nil, false) }
        if let spot = situation?.slideSpot(before: meeting, goal: distanceToGoal, quarterback: qb, defender: safety, seed: seed) {
            return (spot, nil, true)
        }
        let tackle = chance(0.82 + (safety.skills.technique - qb.skills.power) * 0.004)
        return draw.unit() < tackle ? (meeting, safety.id, false) : (min(distanceToGoal, freeRun), nil, false)
    }
}
