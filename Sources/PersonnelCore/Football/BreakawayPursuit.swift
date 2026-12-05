import Foundation

/// A defender who ended the breakaway in bounds or forced the runner out.
struct OpenRunStop: Codable, Equatable {
    let defenderID: Int
    let forcedOut: Bool
    /// Closed a forward lane and sent the runner to the defender who completed the stop.
    let redirectedBy: Int?
    var recoveredToTackle: Bool?
}

private struct GroundPoint {
    var downfield, across: Double
    static func + (a: Self, b: Self) -> Self {
        .init(downfield: a.downfield + b.downfield, across: a.across + b.across)
    }
    static func - (a: Self, b: Self) -> Self {
        .init(downfield: a.downfield - b.downfield, across: a.across - b.across)
    }
    static func * (a: Self, b: Double) -> Self { .init(downfield: a.downfield * b, across: a.across * b) }
    var length: Double { hypot(downfield, across) }
    func limited(to magnitude: Double) -> Self { self * min(1, magnitude / max(0.001, length)) }
    func moving(towards target: Self, by step: Double) -> Self { self + (target - self).limited(to: step) }
}
private struct RunChaser {
    let player: Athlete
    var location, velocity: GroundPoint
    let releaseTime, topSpeed, acceleration, lookAhead: Double
    var wrapDraw: Double
    var misses = 0
    var outOfPlayUntil: Double = 0

    init(
        _ slot: Int, group: Formation, shell: Coverage, singleHigh: Bool, lowSafety: Int?, coverageKey: Int,
        seed: UInt64, flow: Double, lineTime: Double
    ) {
        let body = group.defense[slot]
        player = body
        var roll = RandomSource(seed: seed ^ UInt64(slot) &* 0x0a73_b2c8_4d34_8edb)
        let nominal = RunSupportApproach(
            group: group, slot: slot, shell: shell, singleHigh: lowSafety != nil, seed: seed, alignmentKey: slot)
        let side = slot == 6 || slot == 8 || slot == 10 ? 1.0 : -1.0
        let box = slot == lowSafety
        var across = nominal.width
        var downfield = nominal.depth
        var read = nominal.readTime
        if slot == 7 || slot == 8 { across = side * (6.8 + 13 * pow(roll.unit(), 1.35)) }
        if box {
            if singleHigh {
                across = -5.4
                downfield = 4.8
                read = 1.12 + 0.45 * roll.unit()
            } else {
                let receiver = group.offense[coverageKey].skills
                let s = body.skills
                across = side * (4 + roll.unit() * (coverageKey == 9 ? 4.5 : 7.0))
                downfield = 0.5 + 4.6 * roll.unit()
                let pos = (receiver.power - s.power) * 0.014 + (receiver.technique - s.technique) * 0.015
                read = max(1.15, 2.0 + pos + (roll.unit() - 0.5) * 1.05 + (71 - s.awareness) * 0.008)
            }
        }
        if slot == 6 {
            let blocker = group.offense[10].skills
            let s = body.skills
            let sustain = (blocker.power - s.power) * 0.012 + (blocker.technique - s.technique) * 0.016
            read = max(1.15, 2.40 + sustain + (roll.unit() - 0.5) * 1.25 + (73 - s.awareness) * 0.011)
            across = side * (group.personnel.twoTightEnds ? 3.3 + roll.unit() * 2.5 : 4.6 + roll.unit() * 4)
        }
        let opened = lineTime - read
        let near = across * flow >= 0
        let aware = (body.skills.awareness - 65) / 100
        let u = roll.unit()
        let v = roll.unit()
        let lateral: Double
        let downhill: Double
        if box {
            lateral = flow * (0.10 + 5.5 * u)
            downhill = 0.1 + 2.5 * v
        } else if slot >= 9 {
            lateral = flow * (near ? -2.1 + 8.7 * u : 1.25 + 6.35 * u)
            downhill = near ? -4.0 + 4.3 * v : -3.0 + 3.8 * v
        } else {
            lateral = flow * (near ? -2.75 + 7.8 * u : 0.4 + 6.1 * u)
            downhill = near ? -1.3 + 4.1 * v : -0.15 + 3.8 * v
        }
        // The ball's lateral motion is visible before it crosses the line.
        // The playside corner holds the receiver's outside release; the other
        // deep players carry their pursuit across the formation.
        let readFlow = max(0, lineTime - (1.16 + roll.unit() * 0.42 - aware * 0.4))
        let releaseStep = (slot < 9 && near ? 1.3 : 0) * flow
        location = GroundPoint(
            downfield: downfield + downhill * (slot < 9 ? 0.58 : 0.18),
            across: across + releaseStep + lateral * readFlow * 0.75)
        velocity = GroundPoint(downfield: downhill, across: lateral)
        releaseTime = max(0, -opened) + max(0.02, 0.20 - 0.3 * aware + roll.unit() * 0.24)
        topSpeed = max(6.5, min(11.25, 8.95 + (body.skills.speed - 65) * 0.050 + roll.unit() * 0.35))
        acceleration = max(3.1, 5.15 + (body.skills.speed - 65) * 0.035)
        lookAhead = 0.58 + roll.unit() * 0.77 + aware * 0.65
        wrapDraw = roll.unit()
    }

    mutating func chase(
        _ runner: GroundPoint, travel: GroundPoint, time: Double, step: Double, left: Double, right: Double
    ) {
        if time >= max(releaseTime, outOfPlayUntil) {
            let separation = runner - location
            let reserve = abs(separation.across) > 6 && separation.downfield > -8 ? 0.36 * lookAhead : 0.02
            var direction = separation
            // Lead the runner only as far as the defender can actually accelerate and turn.
            for horizon in [0.2, 0.4, 0.65, 0.9, 1.2, 1.5, 1.85, 2.25, 2.7, 3.25, 4.0, 5.0] {
                var target = runner + travel * (horizon + reserve)
                target.across = max(left + 0.35, min(right - 0.35, target.across))
                direction = target - location
                let length = max(0.01, direction.length)
                let along = (velocity.downfield * direction.downfield + velocity.across * direction.across) / length
                let cross = abs(velocity.downfield * direction.across - velocity.across * direction.downfield) / length
                let runTime = max(0, horizon - 0.12 * cross / acceleration)
                let accelTime = min(runTime, max(0, (topSpeed - along) / acceleration))
                let limit =
                    along * accelTime + 0.5 * acceleration * accelTime * accelTime + topSpeed * (runTime - accelTime)
                if length - 0.9 <= limit { break }
            }
            let desired = direction * (topSpeed / max(0.001, direction.length))
            velocity = velocity.moving(towards: desired, by: acceleration * step)
        }
        location = location + velocity * step
    }
}

enum BreakawayPursuit {
    struct Finish {
        let yards: Int
        let firstContact: RunRead.Contact?
        let stop: OpenRunStop?
    }

    /// The original high safety has already lost his angle. A reachable second
    /// defender can change the finish before the runner reaches his projected spot.
    static func resolve(
        in group: Formation, zone: Bool, safetyDown singleHigh: Bool, shell: Coverage, read: RunRead,
        fatigue tired: Double, yardsToGoal toGoal: Int, seed: UInt64, projectedGain: Double, hashOffset: Double = 0
    ) -> Finish? {
        var roll = RandomSource(seed: seed ^ 0x5d17_c67b_2f82_4af1)
        let back = group.back
        let nominalSide = group.tackle.id == group.offense[2].id ? -1.0 : 1.0
        let track = RunFitArrival.runnerTrack(
            in: group, zone: zone, read: read, front: nil, optionGive: false, draw: roll.unit())
        let side = track == .cutback ? -nominalSide : nominalSide
        let edgeBlock =
            (group.tackle.skills.technique + group.tackle.skills.power - group.edge.skills.technique
                - group.edge.skills.speed) / 2
        let widen = track == .outside || roll.unit() < min(0.58, max(0.18, 0.34 + edgeBlock * 0.005))
        let width = side * (widen ? 4.6 + 13.0 * pow(roll.unit(), 1.45) : 0.3 + 6.7 * roll.unit())
        let lineTime = 2.18 + abs(width) * 0.035 + (roll.unit() - 0.5) * 0.47 + (read.pressed ? 0.16 : 0)
        // The game stores a longitudinal spot. Center the ball between the two hashes.
        let left = -80.0 / 3 - hashOffset
        let right = 80.0 / 3 - hashOffset
        var point = GroundPoint(downfield: 0, across: width)
        let top = max(7.0, min(11.2, 8.40 + (back.skills.speed - 65) * 0.053 - tired * 0.35))
        let sprint = 1.38 + (back.skills.speed - 65) * 0.022 + roll.unit() * 0.65
        let sideways = (widen ? 1.7 + 4.4 * roll.unit() : 0.35 + 4.35 * roll.unit()) * side
        var pace = GroundPoint(
            downfield: 4.40 + (back.skills.speed - 65) * 0.035 + roll.unit() * 1.10, across: sideways)
        // Underneath coverage keys an actual eligible receiver. A staff decision
        // to send the safety into the run fit is a different duty.
        var coverage = RandomSource(seed: seed ^ 0xe94f_6215_9cd6_37a3)
        let inner = group.offense[9]
        let extra = group.offense[10]
        func threat(_ p: Athlete) -> Double { (p.skills.technique + p.skills.hands + p.skills.speed) / 3 }
        let coverageKey = !group.personnel.nickel && threat(extra) > threat(inner) + 6 ? 10 : 9
        let mismatch =
            threat(group.offense[coverageKey]) - (group.defense[5].skills.speed + group.defense[5].skills.technique) / 2
        let singleShare: Double
        switch shell {
        case .press: singleShare = 0.78 + mismatch * 0.004
        case .disguise: singleShare = 0.49 + mismatch * 0.004 + (group.personnel.underCenter == true ? 0.08 : 0)
        case .quarters: singleShare = 0
        }
        let lowSafety =
            singleHigh ? 9 : coverage.unit() < min(0.95, max(0, singleShare)) ? (coverageKey == 9 ? 9 : 10) : nil
        var defenders = (group.personnel.nickel ? 6...10 : 7...10).map {
            RunChaser(
                $0, group: group, shell: shell, singleHigh: singleHigh, lowSafety: lowSafety, coverageKey: coverageKey,
                seed: seed, flow: side, lineTime: lineTime)
        }
        let beatenSafetyID = singleHigh ? group.defense[10].id : group.defense[9].id
        let endOfRun = min(Double(toGoal), projectedGain)
        var first: RunRead.Contact?
        var steeringDefender: Int?
        var lastCutTime = -20.0
        var cutLateralSpeed = sideways
        var cutOrigin: (width: Double, lateralSpeed: Double, time: Double)?
        let footwork = 0.72 + (back.skills.awareness + back.skills.technique - 130) * 0.0028
        let finishDrive = roll.unit()
        let step = 0.12
        var clearedPrimary = false
        var time = 0.0

        func stopped(_ mark: Double, by defenderID: Int, forcedOut: Bool) -> Finish {
            let redirect = time - lastCutTime < 1.15 && steeringDefender != defenderID ? steeringDefender : nil
            let recovered = !forcedOut && defenders.contains { $0.player.id == defenderID && $0.misses > 0 }
            let stop = OpenRunStop(defenderID: defenderID, forcedOut: forcedOut, redirectedBy: redirect,
                                   recoveredToTackle: recovered ? true : nil)
            let gain = min(toGoal - 1, Int(mark.rounded()))
            return Finish(yards: gain, firstContact: first, stop: stop)
        }
        func forcedSideline(at exit: GroundPoint, time exitTime: Double) -> Finish? {
            let sign = exit.across > 0 ? 1.0 : -1.0
            // A runner's original path would still be in bounds. The defender who
            // removed that path is still on his inside shoulder and limits progress.
            guard let cut = cutOrigin, let id = steeringDefender, id != beatenSafetyID, exitTime - cut.time < 0.78,
                let chase = defenders.first(where: { $0.player.id == id }), (exit - chase.location).length < 2.25,
                (exit.across - chase.location.across) * sign > 0, (pace.across - cut.lateralSpeed) * sign > 0.55,
                (exit.across - (cut.width + cut.lateralSpeed * (exitTime - cut.time))) * sign > 0.42,
                exit.downfield - chase.location.downfield < 1.65
            else { return nil }
            return stopped(exit.downfield, by: id, forcedOut: true)
        }
        while point.downfield < endOfRun && time < 25 {
            if !clearedPrimary, let peer = defenders.first(where: { $0.player.id == beatenSafetyID }),
                point.downfield > peer.location.downfield + 1.0 && point.downfield >= 5.0
            {
                clearedPrimary = true
            }

            let distanceToEdge = min(right - point.across, point.across - left)
            var desire = sideways * max(0.12, min(1.0, 1.25 - point.downfield / 45))
            if time - lastCutTime < 1.35 { desire = cutLateralSpeed }
            if distanceToEdge < 4 && time - lastCutTime > 1.35 { desire *= max(0, (distanceToEdge - 0.55) / 3.45) }
            let nominal = GroundPoint(downfield: sqrt(max(1, top * top - desire * desire)), across: desire)
            pace = pace.moving(towards: nominal, by: sprint * step)
            if point.downfield >= 3.5 && time - lastCutTime > 0.95 {
                let horizon = 0.58
                let threats = defenders.indices.filter {
                    time >= max(defenders[$0].releaseTime, defenders[$0].outOfPlayUntil)
                }
                let projected = point + pace * horizon
                if let near = threats.min(by: {
                    (defenders[$0].location + defenders[$0].velocity * horizon - projected).length
                        < (defenders[$1].location + defenders[$1].velocity * horizon - projected).length
                }) {
                    let block = defenders[near]
                    let gap = (block.location + block.velocity * horizon - projected).length
                    if gap < 1.25 + footwork && block.location.downfield > point.downfield - 0.8
                        && (block.location - point).length > 1.45
                    {
                        let evade = block.location.across > projected.across ? -1.0 : 1.0
                        let cut = GroundPoint(
                            downfield: pace.downfield * 0.91, across: pace.across + evade * (2.6 + 1.9 * footwork))
                        let alternate = point + cut * horizon
                        let alternateGap =
                            threats.map {
                                (defenders[$0].location + defenders[$0].velocity * horizon - alternate).length
                            }.min() ?? 100
                        if alternateGap > gap + 0.5 && alternate.across > left - 0.7 && alternate.across < right + 0.7 {
                            cutOrigin = (point.across, pace.across, time)
                            steeringDefender = block.player.id
                            lastCutTime = time
                            cutLateralSpeed = cut.across
                            pace = pace.moving(towards: cut, by: 1.2 + footwork).limited(
                                to: min(top, pace.length * 0.97))
                        }
                    }
                }
            }
            let next = point + pace * step
            let edgeFraction =
                next.across > right
                ? (right - point.across) / (next.across - point.across)
                : next.across < left ? (left - point.across) / (next.across - point.across) : Double.infinity
            let endFraction =
                next.downfield >= endOfRun
                ? (endOfRun - point.downfield) / (next.downfield - point.downfield) : Double.infinity
            let until = min(1, edgeFraction, endFraction)
            var hit: (index: Int, at: Double, offset: GroundPoint)?
            for i in defenders.indices {
                let start = defenders[i].location
                defenders[i].chase(point, travel: pace, time: time, step: step, left: left, right: right)
                guard clearedPrimary, point.downfield >= 4.5,
                    time >= max(defenders[i].releaseTime, defenders[i].outOfPlayUntil)
                else { continue }
                if defenders[i].player.id == beatenSafetyID && defenders[i].misses == 0
                    && (steeringDefender == nil || steeringDefender == beatenSafetyID || time - lastCutTime > 1.15)
                {
                    continue
                }
                let startGap = start - point
                let change = (defenders[i].location - next) - startGap
                // Use the earliest intersection before a boundary or goal crossing.
                let closure = startGap.downfield * change.downfield + startGap.across * change.across
                let span = change.downfield * change.downfield + change.across * change.across
                let radius = 1.08
                let outside =
                    startGap.downfield * startGap.downfield + startGap.across * startGap.across - radius * radius
                if outside > 0 && (closure >= 0 || closure * closure < span * outside) { continue }
                let t =
                    outside <= 0
                    ? 0 : (-closure - sqrt(max(0, closure * closure - span * outside))) / max(span, 0.000001)
                if t >= 0 && t < until && (hit == nil || t < hit!.at) { hit = (i, t, startGap + change * t) }
            }
            if let hit, hit.at < until {
                let i = hit.index
                let chaser = defenders[i]
                let mark = point.downfield + pace.downfield * step * hit.at
                let position = point + pace * (step * hit.at)
                let approach = hit.offset
                let square = max(
                    -1,
                    min(
                        1,
                        (approach.downfield * pace.downfield + approach.across * pace.across)
                            / max(0.1, approach.length * pace.length)))
                let grip =
                    0.56 + square * 0.19
                    + (chaser.player.skills.technique + chaser.player.skills.power - 2 * back.skills.power) * 0.0030
                let secured = chaser.wrapDraw < min(0.92, max(0.16, grip))
                if first == nil {
                    first = RunRead.Contact(
                        defenderID: chaser.player.id, escaped: !secured,
                        yardsFromLine: min(toGoal - 1, Int(mark.rounded())))
                }
                if secured {
                    let drive = max(
                        0.15,
                        min(
                            3.5,
                            0.24 + (1 - square) * 0.65 + (back.skills.power - chaser.player.skills.power) * 0.013
                                + finishDrive * 0.75))
                    let gain = mark + drive
                    let shove = -approach.across / max(0.01, approach.length)
                    let carrySide =
                        position.across + drive * pace.across / max(1, pace.downfield) + shove
                        * min(1.15, max(0.1, 0.58 + (chaser.player.skills.power - back.skills.power) * 0.013))
                    let endGoal = gain >= Double(toGoal) ? (Double(toGoal) - mark) / drive : Double.infinity
                    let exitW = carrySide > right ? right : carrySide < left ? left : nil
                    let endSide =
                        exitW.map { ($0 - position.across) / (carrySide - position.across) } ?? Double.infinity
                    if endGoal <= 1 && endGoal <= endSide {
                        return Finish(yards: toGoal, firstContact: first, stop: nil)
                    }
                    if let edgeW = exitW, endSide <= 1 {
                        guard (edgeW > 0 ? shove : -shove) > 0.2 else { return nil }
                        return stopped(mark + drive * endSide, by: chaser.player.id, forcedOut: true)
                    }
                    return stopped(gain, by: chaser.player.id, forcedOut: false)
                }
                let recovery = TackleRecovery(chaser.player, seed: seed, miss: chaser.misses + 1)
                defenders[i].misses += 1
                defenders[i].outOfPlayUntil = time + step * hit.at + recovery.delay
                // Keep the stumble's momentum through the contact instead of snapping the defender backward.
                defenders[i].velocity = defenders[i].velocity * 0.28
                defenders[i].wrapDraw = recovery.wrap
                pace = pace * 0.83
            }
            if edgeFraction < endFraction && edgeFraction <= 1 {
                return forcedSideline(at: point + (next - point) * edgeFraction, time: time + step * edgeFraction)
            }
            if endFraction <= 1 { return nil }
            point = next
            time += step
        }
        return nil
    }
}
