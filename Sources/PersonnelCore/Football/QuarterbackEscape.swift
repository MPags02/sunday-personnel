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

    /// A stationary pocket passer can climb inside an outside arc and throw on schedule.
    /// The interior and any additional rusher must both leave room for the release.
    func climbToThrow(quarterback: Athlete, edge: Athlete?, pocketDepth: Double, pressure: Double,
                      closingTime: Double, firstRelease: Double, seed: UInt64) -> Double? {
        guard lane == .interior, let edge, pocketDepth > 3,
              firstRelease > pressure + closingTime else { return nil }
        let untilRelease = firstRelease - pressure
        guard room > untilRelease + 0.12 else { return nil }
        var feet = RandomSource(seed: seed ^ 0xb4790c83d0721567)
        // The normal hitch starts before contact. A rusher turning sharply has less arc to lose.
        let step = min(pocketDepth - 1, 0.8 + 1.1 * feet.unit())
        let redirectSpeed = 3.15 + (edge.skills.speed - 68) * 0.017 + (edge.skills.technique - 68) * 0.020
        let untilPursuit = closingTime + step / max(2.1, redirectSpeed)
        guard untilRelease <= untilPursuit else { return nil }
        let onTime = 0.39 + (quarterback.skills.awareness - 68) * 0.009
            + (quarterback.skills.technique - 68) * 0.005 + (quarterback.style.patience - 0.5) * 0.16
        return feet.unit() < chance(onTime) ? step : nil
    }

    func gain(qb: Athlete, cover: Athlete?, safety: Athlete?, shell: Coverage, distanceToGoal: Int,
              seed: UInt64, onFirstTackle: (Int) -> Void = { _ in }) -> (yards: Int, tackler: Int?) {
        var draw = RandomSource(seed: seed ^ 0x2c1d9aa97d438a33)
        let cushion = shell == .quarters ? 3.1 : shell == .disguise ? 2.2 : 1.6
        let rally = cover.map { ($0.skills.awareness - 68) * 0.027 } ?? 0
        let first = max(1, Int((cushion + min(1.7, room) + draw.unit() * 5.2 - rally).rounded(.down)))
        let pursuit = cover?.skills.speed ?? firstPursuit
        let speedEdge = qb.skills.speed - pursuit
        let outside = lane == .edge ? 0.065 : 0.0
        guard draw.unit() < chance(0.28 + speedEdge * 0.005 + outside) else {
            if first < distanceToGoal, let cover { onFirstTackle(cover.id) }
            return (min(distanceToGoal, first), nil)
        }
        let stride = draw.unit()
        let openGain = first + 2 + Int(stride * stride * max(9, 21 + speedEdge * 0.14))
        let freeRun = draw.unit() < chance(0.075 + speedEdge * 0.003)
            ? openGain + draw.integer(8...38) : openGain
        guard let safety, safety.id != cover?.id else { return (min(distanceToGoal, freeRun), nil) }
        // The high safety reads the keeper, drives downhill and meets him upfield.
        let downhill = (safety.skills.awareness - 68) * 0.065 + (safety.skills.speed - qb.skills.speed) * 0.055
        let depth = shell == .quarters ? 13 : shell == .disguise ? 15 : 17
        let meeting = max(first + 1, depth + Int((draw.unit() * 6 - 2 - downhill).rounded()))
        guard meeting < min(freeRun, distanceToGoal) else { return (min(distanceToGoal, freeRun), nil) }
        let tackle = chance(0.82 + (safety.skills.technique - qb.skills.power) * 0.004)
        return draw.unit() < tackle ? (meeting, safety.id) : (min(distanceToGoal, freeRun), nil)
    }
}
