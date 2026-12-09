import Foundation

/// The first tackler has already secured the runner. This describes the existing
/// forward drive through his grip, ending at the original unassisted spot.
struct HeldRunDrive {
    let pace, drag, untilDown, soloTravel, entrySpeed: Double
    let runner: Athlete

    /// The second defender's share of the work that brought the runner to a stop. At this share or
    /// more the two defenders made the tackle together: two assists and no primary tackler, the same
    /// line that splits a sack between two rushers.
    static let equalShare = 0.30

    /// The share of his speed the runner keeps through the first tackler's grip.
    static func grip(runner: Athlete, tackler: Athlete, tired: Double) -> Double {
        max(0.56, min(0.90, 0.72 + (runner.skills.power - tackler.skills.power) * 0.004 - tired * 0.02))
    }

    init?(soloTravel: Double, entrySpeed: Double, runner: Athlete, tackler: Athlete, tired: Double) {
        guard soloTravel > 0.4 else { return nil }
        self.runner = runner
        self.soloTravel = soloTravel
        self.entrySpeed = entrySpeed
        pace = entrySpeed * Self.grip(runner: runner, tackler: tackler, tired: tired)
        drag = pace * pace / (2 * soloTravel)
        untilDown = pace / drag
    }

    func traveled(at time: Double) -> Double { time * (pace - 0.5 * drag * time) }

    func stopped(at time: Double, by second: Athlete, leverage: Double) -> Double? {
        guard time < untilDown else { return nil }
        let remaining = pace - drag * time
        let force = force(of: second, leverage: leverage)
        let withHelp = traveled(at: time) + remaining * remaining / (2 * (drag + force))
        return soloTravel - withHelp >= 0.4 ? withHelp : nil
    }

    /// How hard a second defender who joins the wrap drives the runner back. The runner's power already set how far
    /// he carries the first tackler (his grip and his solo travel), so the helper's drive is his own, against an
    /// ordinary 65 power and technique.
    private func force(of second: Athlete, leverage: Double) -> Double {
        let drive = max(1.0, 3.8 + (second.skills.power + second.skills.technique - 130) * 0.045)
        return drive * (0.65 + 0.35 * leverage)
    }

    /// The share of the runner's speed at first contact that a second defender takes away after joining
    /// at `time`. The first tackler's hit and everything his grip does before the join are his alone.
    /// Two defenders who hit together split the rest by force. A late hand on a runner who is nearly
    /// down does almost nothing.
    func share(at time: Double, by second: Athlete, leverage: Double) -> Double {
        guard time < untilDown, entrySpeed > 0 else { return 0 }
        let remaining = pace - drag * max(0, time)
        let force = force(of: second, leverage: leverage)
        return remaining * force / (drag + force) / entrySpeed
    }

    /// True when a second defender who joins at `time` does an equal share of the tackle.
    func equal(at time: Double, by second: Athlete, leverage: Double) -> Bool {
        share(at: time, by: second, leverage: leverage) >= Self.equalShare
    }
}

extension RunFitArrival {
    private var slope: Double { trackWidth * (track == .outside ? 0.045 : 0.019) }
    private var fitterSide: Double { fitWidth - trackWidth - slope * fitDepth }

    /// A linebacker coming downhill can take speed out of a secured backfield wrap.
    /// A fitter moving alongside the back has much less opposing momentum.
    func travelThroughBackfieldWrap(at contact: Double, ordinary: Double, approach: HandoffApproach,
                                   runner: Athlete, pressed: Bool, tired: Double, seed: UInt64) -> Double {
        guard contact < 0, contact > -approach.depth, ordinary > 0, defender.position == .lb else { return ordinary }
        let runnerForward = approach.upfield(pressed: pressed)
        let timeAfterExchange = (approach.depth + contact) / runnerForward
        let side = trackWidth < 0 ? -1.0 : 1.0
        let widthAtExchange = (track == .cutback ? -side : side) * approach.meshWidth
        let fraction = (approach.depth + contact) / approach.depth
        let widthAtWrap = widthAtExchange + fraction * (trackWidth - widthAtExchange)
        let runnerAcross = (trackWidth - widthAtExchange) / approach.depth * runnerForward

        let downhill = fitDepth - contact, across = widthAtWrap - fitWidth
        let distance = hypot(downhill, across)
        let runnerSpeed = hypot(runnerForward, runnerAcross)
        let opposition = max(0, (downhill * runnerForward - across * runnerAcross) / (distance * runnerSpeed))
        let runningTime = approach.time + timeAfterExchange - (0.36 + (75 - defender.skills.awareness) * 0.005)
        let topSpeed = max(3.8, 5.4 + (defender.skills.speed - 65) * 0.038)
        guard runningTime > 0, distance - 0.65 <= topSpeed * runningTime else { return ordinary }
        let defenderForward = min(topSpeed, distance / runningTime) * downhill / distance
        var balance = RandomSource(seed: seed ^ 0x72a04136dce74b21)
        let resistance = (defender.skills.technique + defender.skills.power) * 0.5
        let leverage = max(0.55, min(1.4, 1 + (resistance - runner.skills.power) * 0.009 + tired * 0.07))
        let pairForward = max(0, (runnerForward - defenderForward * opposition * leverage) * 0.5)
        let timeToGround = 0.55 + (balance.unit() + balance.unit()) * 0.38
        let fall = 0.45 + 0.55 * balance.unit() + 0.15 * runnerForward
        let squareTravel = min(ordinary, fall + pairForward * timeToGround)
        return ordinary + (squareTravel - ordinary) * opposition * min(1, -contact / 0.5)
    }

    /// A linebacker who catches the back beyond his original depth is running
    /// downfield with him. Their motion at the wrap determines how far they carry.
    func travelInPursuit(at contact: Double, ordinary: Double, runner: Athlete, tired: Double,
                         pressed: Bool, seed: UInt64) -> Double {
        let pastAlignment = contact - fitDepth
        guard linebackerAssignment, pastAlignment > 0 else { return ordinary }
        let path = RunSupportTrack(fit: self, runner: runner, pressed: pressed, seed: seed)
        let runnerForward = path.runnerSpeed / hypot(1, path.slope)
        var balance = RandomSource(seed: seed ^ 0x86b5d094d24b103f)
        let footing = balance.unit() + balance.unit() + balance.unit() - 1.5
        let resistance = (defender.skills.power + defender.skills.technique) / 2
        let stopTime = max(0, 1 + footing + (runner.skills.power - resistance) * 0.008 - tired * 0.12)
        let travel = 0.5 * runnerForward * stopTime
        // The contact mark describes the ball. The players' shoulders can
        // still be level as he first draws alongside his original landmark.
        return ordinary + (travel - ordinary) * min(1, pastAlignment / 0.75)
    }

    func closingFit(after first: SupportRunContact, fittedDepth: Double, soloTravel: Double,
                    runner: Athlete, tired: Double) -> (depth: Double, shared: Bool)? {
        let gap = fittedDepth - first.depth, side = fitterSide
        guard first.player.id != defender.id, gap >= 0.35, soloTravel > gap + 0.35,
              abs(first.approachSide) > 0.35, abs(side) > 0.35, first.approachSide * side < 0 else { return nil }
        let incoming = first.runnerSpeed / hypot(1, slope)
        guard let drive = HeldRunDrive(soloTravel: soloTravel, entrySpeed: incoming, runner: runner,
                                       tackler: first.player, tired: tired) else { return nil }
        let atFit = (drive.pace - sqrt(max(0, drive.pace * drive.pace - 2 * drive.drag * gap))) / drive.drag
        let plant = max(0.08, 0.17 + (72 - defender.skills.technique) * 0.0025)
        let join = max(atFit, gap / incoming + plant)
        guard join < drive.untilDown, drive.traveled(at: join) - gap <= 0.70 else { return nil }
        let leverage = min(1, abs(side) / max(1, hypot(fitWidth - trackWidth, fitDepth - fittedDepth)))
        guard let stopped = drive.stopped(at: join, by: defender, leverage: leverage) else { return nil }
        return (first.depth + stopped, drive.equal(at: join, by: defender, leverage: leverage))
    }

    /// The first fitter has the runner wrapped up. Each other box defender comes from where he lined up, once his
    /// blocker loses him (his timed shed) or, with nobody on him, once he reads the run, and drives at the wrap as it
    /// moves. The first one there ends the carry with the first tackler. A defender still blocked never arrives.
    func trailingFit(in group: Formation, at contact: Double, soloTravel: Double, blocks: [RunBlock],
                     safetyDown: Bool, pressed: Bool, tired: Double, seed: UInt64)
        -> (player: Athlete, depth: Double, shared: Bool)? {
        guard contact >= 0, soloTravel > 0.4 else { return nil }
        let path = RunSupportTrack(fit: self, runner: group.back, pressed: pressed, seed: seed)
        guard let drive = HeldRunDrive(soloTravel: soloTravel, entrySpeed: path.runnerSpeed / hypot(1, slope),
                                       runner: group.back, tackler: defender, tired: tired) else { return nil }
        let atContact = path.time(at: contact)
        var winner: (player: Athlete, depth: Double, time: Double, shared: Bool)?
        for slot in Array(0...6) + (safetyDown ? [9] : []) {
            let player = group.defense[slot]
            guard player.id != defender.id,
                  let start = RunBlocking.alignment(of: player, in: group, safetyDown: safetyDown) else { continue }
            // A climber's times are with the linebacker he climbs to; everyone else's with the man he is charted on.
            let engaged = blocks.filter { ($0.climbTenths != nil ? $0.climbsTo : $0.defenderID) == player.id
                && $0.contactTenths != nil }
            guard !engaged.contains(where: { $0.shedTenths == nil }) else { continue }
            let read = 0.33 + (75 - player.skills.awareness) * 0.006
            let free = engaged.compactMap { $0.shedTenths.map { Double($0) / 10 + 0.12 } }.reduce(read, max)
            let speed = 3.6 + player.skills.speed * 0.034
            let plant = max(0.07, 0.15 + (72 - player.skills.technique) * 0.0025)
            let side = start.width - trackWidth - slope * start.depth
            func approach(at time: Double) -> (arrival: Double, width: Double, mark: Double) {
                let mark = contact + drive.traveled(at: time), width = path.width(at: mark)
                return (free + hypot(start.width - width, start.depth - mark) / speed + plant, width, mark)
            }
            var time = 0.0
            while time < drive.untilDown {
                if approach(at: time).arrival <= atContact + time {
                    var low = max(0, time - 0.10), high = time
                    if time > 0 {
                        for _ in 0..<5 {
                            let middle = (low + high) / 2
                            if approach(at: middle).arrival <= atContact + middle { high = middle } else { low = middle }
                        }
                    }
                    if let prior = winner, prior.time <= high { break }
                    let impact = approach(at: high)
                    let leverage = min(1, abs(side) / max(1, hypot(start.width - impact.width, start.depth - impact.mark)))
                    if let yards = drive.stopped(at: high, by: player, leverage: leverage) {
                        winner = (player, contact + yards, high, drive.equal(at: high, by: player, leverage: leverage))
                    }
                    break
                }
                time += 0.10
            }
        }
        return winner.map { ($0.player, $0.depth, $0.shared) }
    }

    /// The box fitted first. An outside player must clear his assignment and
    /// close across the advancing runner before that original wrap is finished.
    func closingSupport(in group: Formation, at first: Double, soloTravel: Double, shell: Coverage,
                        safetyDown: Bool, pressed: Bool, tired: Double, seed: UInt64, goalLine: Int? = nil)
        -> (player: Athlete, depth: Double, shared: Bool)? {
        let side = fitterSide
        let end = goalLine.map(Double.init) ?? .infinity
        guard first >= 0.5, first < end, abs(side) > 0.35, soloTravel > 0.4 else { return nil }
        let path = RunSupportTrack(fit: self, runner: group.back, pressed: pressed, seed: seed)
        let atFirst = path.time(at: first)
        guard let drive = HeldRunDrive(soloTravel: soloTravel, entrySpeed: path.runnerSpeed / hypot(1, slope),
                                       runner: group.back, tackler: defender, tired: tired) else { return nil }
        let firstSlot = group.personnel.nickel && !group.personnel.twoTightEnds ? 6 : 7
        var winner: (player: Athlete, depth: Double, time: Double, shared: Bool)?
        for slot in firstSlot...10 {
            if safetyDown && slot == 9 { continue }
            let other = RunSupportApproach(group: group, slot: slot, shell: shell, singleHigh: safetyDown,
                                           seed: seed, goalLine: goalLine)
            let otherSide = other.width - trackWidth - slope * other.depth
            guard other.player.id != defender.id, abs(otherSide) > 0.35, side * otherSide < 0 else { continue }
            let plant = max(0.07, 0.15 + (72 - other.player.skills.technique) * 0.0025)
            func approach(at time: Double) -> (arrival: Double, width: Double, mark: Double) {
                let distance = drive.traveled(at: time), mark = first + distance
                let drift = (side > 0 ? -1.0 : 1.0) * min(0.65, distance * 0.20)
                let width = path.width(at: mark) + drift
                return (other.reach(width: width, depth: mark) + plant, width, mark)
            }
            var time = 0.10
            while time < drive.untilDown {
                if approach(at: time).arrival <= atFirst + time {
                    var low = max(0, time - 0.10), high = time
                    for _ in 0..<5 {
                        let middle = (low + high) / 2
                        if approach(at: middle).arrival <= atFirst + middle { high = middle }
                        else { low = middle }
                    }
                    // Both contact events must remain independently established.
                    // If the outside player was already at the original hit, the
                    // ordinary fitted defender cannot claim first in this case.
                    guard high >= 0.04 else { break }
                    let impact = approach(at: high)
                    guard impact.mark < end else { break }
                    let leverage = min(1, abs(otherSide) / max(1, hypot(other.width - impact.width, other.depth - impact.mark)))
                    if let prior = winner, prior.time <= high { break }
                    if let yards = drive.stopped(at: high, by: other.player, leverage: leverage) {
                        winner = (other.player, first + yards, high, drive.equal(at: high, by: other.player, leverage: leverage))
                    }
                    break
                }
                time += 0.10
            }
        }
        return winner.map { ($0.player, $0.depth, $0.shared) }
    }
}
