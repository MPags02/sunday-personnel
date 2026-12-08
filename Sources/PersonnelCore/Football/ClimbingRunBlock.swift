import Foundation

/// A second-level block on an ordinary handoff. Older gamebooks did not chart this assignment.
public struct ClimbingRunBlock: Codable, Equatable {
    public let blockerID, linebackerID: Int
    public let blockerSealed: Bool
    /// Times from the snap to the mesh and to the carrier's first contact. A seal has no linebacker contact.
    public let exchangeTenths: Int
    public let contactTenths: Int?
}

struct HandoffGapRead {
    let arrival: RunFitArrival
    let chart: ClimbingRunBlock
    let depth: Double

    init?(in group: Formation, combination: RunFrontContact.Combination, approach: HandoffApproach,
          read: RunRead, zone: Bool, safetyDown: Bool, front: RunFrontContact?, leadTarget: Int? = nil,
          random: inout RandomSource) {
        guard front?.acrossAtExchange != true else { return nil }
        let track: RunFitArrival.Track = zone && approach.width > 3.5 ? .outside : .inside
        arrival = RunFitArrival(in: group, track: track, space: 0, safetyDown: safetyDown, scraping: nil,
                                landmarkWidth: approach.width, draw: &random)
        let defender = arrival.defender
        guard arrival.linebackerAssignment, defender.position == .lb else { return nil }
        let side = group.tackle.id == group.offense[2].id ? -1.0 : 1.0
        let fitWidth = arrival.fitWidth * side, fitDepth = arrival.fitDepth
        let trigger = Self.trigger(defender, unit: random.unit())
        let speed = Self.speed(defender)
        let runnerSpeed = approach.upfield(pressed: read.pressed)
        func distance(_ time: Double) -> Double { Self.distance(after: time, trigger: trigger, speed: speed) }
        func back(_ time: Double) -> (depth: Double, width: Double) {
            let travel = max(0, time - approach.time) * runnerSpeed
            let width = approach.meshWidth + travel / approach.depth * (approach.width - approach.meshWidth)
            return (travel - approach.depth, width)
        }
        // Leave the established front contact in place if both defenders reach the same yard of the back's track.
        // A late arrival can still join a tackle, but it cannot establish a separate first collision.
        var low = approach.time
        let stepTime = 1 / runnerSpeed
        var high = min(approach.time + approach.depth / runnerSpeed, (front?.contactTime ?? .infinity) - stepTime)
        func canReach(_ time: Double) -> Bool {
            let runner = back(time)
            return distance(time) >= hypot(fitDepth - runner.depth, fitWidth - runner.width)
        }
        guard high > low, canReach(high) else { return nil }
        for _ in 0..<8 {
            let mid = (low + high) * 0.5
            if canReach(mid) { high = mid } else { low = mid }
        }
        let meeting = back(high)
        guard meeting.depth < -0.5 else { return nil }
        depth = meeting.depth

        // The opposite member of the actual interior combination climbs to the linebacker.
        // They have to get to the same shoulder. Clearing the nose first costs the blocker time.
        let gateDepth = 1.6
        let fraction = (fitDepth - gateDepth) / (fitDepth - meeting.depth)
        let gateWidth = fitWidth + fraction * (meeting.width - fitWidth)
        let toGate = hypot(fitDepth - gateDepth, fitWidth - gateWidth)
        let linebackerTime = Self.time(toCover: toGate, trigger: trigger, speed: speed)
        let climber = combination.climber
        let hold = (combination.tackle.skills.power - combination.anchor.skills.power) * 0.008
        let reaction = random.unit()
        var blocker = climber
        var blockerTime = arrivalTime(for: climber, from: .init(depth: 0, width: combination.climbWidth),
                                      release: max(0.18, 0.34 + reaction * 0.91 + hold + (70 - climber.skills.awareness) * 0.007))
        if leadTarget == defender.id {
            let lead = group.offense[10]
            if let start = RunBlocking.alignment(of: lead, in: group, safetyDown: safetyDown) {
                blocker = lead
                blockerTime = arrivalTime(for: lead, from: start,
                                          release: max(0.18, 0.25 + reaction * 0.46 + (70 - lead.skills.awareness) * 0.007))
            }
        }
        func arrivalTime(for player: Athlete, from start: FieldPoint, release: Double) -> Double {
            let climbSpeed = 2.6 + player.skills.speed * 0.023
            let reach = 0.47 + player.skills.technique * 0.0035
            let travel = hypot(gateDepth - start.depth, gateWidth - start.width)
            return release + max(0, travel - reach) / climbSpeed
        }
        let sealed = blockerTime <= linebackerTime
        chart = ClimbingRunBlock(blockerID: blocker.id, linebackerID: defender.id, blockerSealed: sealed,
            exchangeTenths: Int((approach.time * 10).rounded()), contactTenths: sealed ? nil : Int((high * 10).rounded()))
    }

    /// When a box defender reads the run, in seconds from the snap, and his downhill speed.
    static func trigger(_ defender: Athlete, unit: Double) -> Double {
        max(0.30, 0.48 + (70 - defender.skills.awareness) * 0.012 + unit * 0.88)
    }
    static func speed(_ defender: Athlete) -> Double { 3.5 + defender.skills.speed * 0.035 }

    /// Yards he has run `time` seconds after the snap. He accelerates from the read to downhill speed over
    /// the first 0.65 seconds.
    static func distance(after time: Double, trigger: Double, speed: Double) -> Double {
        let t = max(0, time - trigger), accelerating = min(0.65, t)
        return speed * (0.5 * accelerating * accelerating / 0.65 + max(0, t - 0.65))
    }

    /// Seconds from the snap until he has run `distance` yards.
    static func time(toCover distance: Double, trigger: Double, speed: Double) -> Double {
        let accelerationDistance = 0.5 * speed * 0.65
        return trigger + (distance < accelerationDistance ? sqrt(2 * distance * 0.65 / speed) : 0.325 + distance / speed)
    }

    func finish(runner: Athlete, approach: HandoffApproach, pressed: Bool, zone: Bool,
                tired: Double, wrap: Double, random: inout RandomSource) -> (yards: Double, escaped: Bool) {
        let fit = LinebackerRunFit(runnerAwareness: runner.skills.awareness, runnerPower: runner.skills.power,
                                   defender: arrival.defender.skills)
        let contact = fit.carryThroughContact(space: 0, stride: wrap, angle: random.unit(), tired: tired)
        let escaped = random.unit() < fit.firstHandoffEscapeChance(for: runner, space: 0, zone: zone, tired: tired)
        if escaped { return (depth + contact.gained + 4 + 7 * wrap * wrap, true) }
        let travel = arrival.travelThroughBackfieldWrap(at: depth, ordinary: contact.gained, approach: approach,
            runner: runner, pressed: pressed, tired: tired, seed: random.state)
        return (depth + travel, false)
    }
}
