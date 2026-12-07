import Foundation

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

    /// An already covered progression can outlast a block. Start the run only while
    /// the QB can still clear the neighboring shoulder without a defender reaching him.
    /// An impatient passer who stayed on his covered first read decides soon after it closes.
    /// A passer whose short first read is open still takes a lane he sees beating that throw (#393).
    static func afterCoveredReads(_ matchup: PassMatchup, ready: Double, depth: Double, edge: Double,
                                  inside: Double, extra: Double, interiorFirst: Bool, outside: Double? = nil,
                                  edgeRusher: Athlete? = nil, seed: UInt64, impatient: Bool = false, openThrow: Int? = nil)
        -> (path: Self, decision: Double, depth: Double)? {
        guard let front = matchup.rushPersonnel, let situation = matchup.scrambleSituation,
              !situation.mustKeepGoing, (!matchup.finalPassingChance || situation.down == 4), let support = matchup.scrambleSupport,
              matchup.screen == nil else { return nil }
        let qb = matchup.quarterback
        var draw = RandomSource(seed: seed ^ 0xca7146d513b2f807)
        let scan = 2.05 + sqrt(draw.unit()) * 2.30 + qb.style.patience * 0.82 - (qb.skills.awareness - 70) * 0.004
        let decision = openThrow != nil ? ready : impatient ? ready + 0.25 + sqrt(draw.unit()) * 1.10 : max(ready + 0.16, scan)
        let threat = min(edge, inside, extra)
        guard decision < threat else { return nil }
        let first = extra < min(edge, inside) ? matchup.blitz?.rusher : (interiorFirst ? front.inside : edgeRusher ?? front.edge)
        // `edge` is the first edge threat. Running outside goes to the side away from the inside rush.
        let lane = Self(interiorFirst: interiorFirst, edge: outside ?? edge, inside: inside, extra: extra,
                        pressure: decision, matchup: matchup, firstRusher: first)
        // A wide end stretches the crease inside. A tight end leaves room for a QB
        // to circle him, but getting around a wide defender takes additional steps.
        let edgeOffset = 3.65 + matchup.edgeWidth * 3.25
        let insideOffset = matchup.interiorShade == true ? 1.75 : 1.10
        let lateral = lane.lane == .interior ? (edgeOffset + insideOffset) / 2 : edgeOffset + 1.1
        let runningSpeed = max(3.5, 5.3 + (qb.skills.speed - 70) * 0.060)
        // He can step up while scanning only as long as the inside block holds.
        // The first danger on a blitz through the A gap also closes that space.
        let insideThreat = matchup.blitz?.lane == .interior ? min(inside, extra) : inside
        let timeToStep = max(0, min(decision - ready, insideThreat - decision - 0.3))
        let climb = min(3.4, timeToStep * runningSpeed * 0.48)
        let takeoffDepth = max(1.5, depth - climb)
        let lineTime = hypot(lateral, takeoffDepth) / runningSpeed
        let firstStep = max(lane.crossing, lineTime * 0.47)
        guard lane.room > lineTime, decision + firstStep < threat else { return nil }
        if lane.lane == .interior && edgeOffset - insideOffset <= 2.8 { return nil }
        let defender = lane.lane == .interior ? support.middle : support.edge
        let visibleGain = (matchup.shell == .quarters ? 5.0 : 3.0)
            + min(2, lane.room - lineTime) + (qb.skills.speed - defender.skills.speed) * 0.07
        let needed = min(situation.distance, matchup.yardsToGoal)
        if situation.down == 4 && visibleGain < Double(needed) { return nil }
        // He gives up an open throw only for a lane that clearly gains more.
        if let openThrow, visibleGain < Double(openThrow) + 5 { return nil }
        // On third down a covered read ends the drive, so a lane short of the sticks still beats a forced throw.
        let conversion = situation.down == 3 ? 0.08 + min(0.10, max(-0.12, (visibleGain - Double(needed)) * 0.04)) : 0
        let willingness = 0.51 + (qb.skills.speed - 70) * 0.013 - (qb.style.risk - 0.5) * 0.40
            + (qb.skills.awareness - 70) * 0.003 + conversion
        guard draw.unit() < chance(willingness) else { return nil }
        return (lane, decision, takeoffDepth)
    }

    func clearsRush(qb: Athlete, sawPressure: Bool, draw: Double) -> Bool {
        let balance = (qb.skills.power - 68) * 0.002
        let advantage = (qb.skills.speed - firstPursuit) * 0.006
        let daylight = min(0.16, max(0, room - crossing) * 0.12)
        return isOpen && draw < chance((sawPressure ? 0.58 : 0.27) + advantage + balance + daylight)
    }

    func gain(qb: Athlete, cover: Athlete?, safety: Athlete?, shell: Coverage, distanceToGoal: Int,
              situation: ScrambleSituation? = nil, goalPursuit: GoalLineScramblePursuit? = nil, seed: UInt64, onCover: (Int) -> Void = { _ in },
              onSafetyArrival: (_ yards: Int, _ underneathYards: Int?) -> Void = { _, _ in },
              onFirstTackle: (Int) -> Void = { _ in }) -> (yards: Int, tackler: Int?, slid: Bool) {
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
            let first = min(first, goalPursuit?.underneath ?? first)
            onCover(first)
            let finish: (yards: Int, tackler: Int?, slid: Bool)
            if let cover, let spot = situation?.slideSpot(before: first, goal: distanceToGoal, quarterback: qb, defender: cover, seed: seed) {
                finish = (spot, nil, true)
            } else {
                if first < distanceToGoal, let cover { onFirstTackle(cover.id) }
                finish = (min(distanceToGoal, first), nil, false)
            }
            // The high safety may have a path to him at or before the underneath defender's stop.
            // Reaching him is charted on its own. It does not take the finish away from that stop.
            if let safety, safety.id != cover?.id, let high = goalPursuit?.high, high <= finish.yards {
                onSafetyArrival(high, cover == nil ? nil : first)
            }
            return finish
        }
        // He got past the underneath defender where they met.
        onCover(first)
        let stride = draw.unit()
        let openGain = first + 2 + Int(stride * stride * max(9, 21 + speedEdge * 0.14))
        let freeRun = draw.unit() < chance(0.075 + speedEdge * 0.003)
            ? openGain + draw.integer(8...38) : openGain
        guard let safety, safety.id != cover?.id else { return (min(distanceToGoal, freeRun), nil, false) }
        // The high safety reads the keeper, drives downhill and meets him upfield.
        let downhill = (safety.skills.awareness - 68) * 0.065 + (safety.skills.speed - qb.skills.speed) * 0.055
        let depth = shell == .quarters ? 13 : shell == .disguise ? 15 : 17
        let ordinaryMeeting = max(first + 1, depth + Int((draw.unit() * 6 - 2 - downhill).rounded()))
        let meeting = min(ordinaryMeeting, goalPursuit?.high ?? ordinaryMeeting)
        guard meeting < min(freeRun, distanceToGoal) else { return (min(distanceToGoal, freeRun), nil, false) }
        if let spot = situation?.slideSpot(before: meeting, goal: distanceToGoal, quarterback: qb, defender: safety, seed: seed) {
            return (spot, nil, true)
        }
        // He reached the quarterback. Whether he finishes him is a separate result.
        onSafetyArrival(meeting, nil)
        let tackle = chance(0.82 + (safety.skills.technique - qb.skills.power) * 0.004)
        return draw.unit() < tackle ? (meeting, safety.id, false) : (min(distanceToGoal, freeRun), nil, false)
    }
}
