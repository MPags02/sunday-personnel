import Foundation

/// Chart only the reps on which the linebacker could make first contact. A front that
/// wins early and a back who gets through to the safety are different exposures.
struct LinebackerRunTape: Codable, Equatable {
    var contacts = 0, early = 0, stopped = 0
    var depthAdvantage = 0.0, expectedStops = 0.0, stopVariance = 0.0, stopSensitivity = 0.0

    static func assignment(for player: Athlete, school: CollegeProgram, snaps: Int) -> CollegeAssignment {
        let program = CollegeProgram.all.firstIndex { $0.name == school.name } ?? 0
        var random = RandomSource(seed: UInt64(player.id) &* 215_189 &+ UInt64(program + 1) &* 7_919)
        let usage = (school.defense == .quarters ? 0.065 : 0.14) * (0.30 + random.unit() * 1.25)
        let reps = Int(Double(snaps) * usage)
        let front = (random.unit() - 0.5) * 0.32
        let neutral = Skills(power: 66, speed: 66, technique: 66, awareness: 66, hands: 66, stamina: 66)
        var tape = Self()
        for _ in 0..<reps {
            let zone = random.unit() < 0.52
            let lane = random.unit() + front
            let runnerSpeed = 48 + random.unit() * 42
            let runnerPower = 48 + random.unit() * 42
            let runnerReads = 48 + random.unit() * 42
            let safetySpeed = 52 + random.unit() * 30
            let tired = random.unit() * 0.24
            let bypass = min(0.42, max(0.16, 0.31 + (runnerSpeed - safetySpeed) * 0.003 - tired * 0.15))
            if lane < 0.20 || (lane > 0.82 && random.unit() < bypass) { continue }
            let space = min(1, (lane - 0.20) / 0.80)
            let fit = LinebackerRunFit(runnerAwareness: runnerReads, runnerPower: runnerPower, defender: player.skills)
            let reference = LinebackerRunFit(runnerAwareness: runnerReads, runnerPower: runnerPower, defender: neutral)
            // The same lane and runner timing enter both depths and cancel in the comparison.
            let expectedDepth = reference.contactDepth(space: space, stride: 0.5, timingGain: 0)
            let depth = fit.contactDepth(space: space, stride: random.unit(), timingGain: 0)
            tape.contacts += 1
            if depth <= expectedDepth { tape.early += 1 }
            tape.depthAdvantage += expectedDepth - depth
            let stop = 1 - reference.escapeChance(space: space, zone: zone, tired: tired)
            tape.expectedStops += stop
            tape.stopVariance += stop * (1 - stop)
            tape.stopSensitivity += LinebackerRunFit.contactSensitivity(zone: zone)
            if random.unit() >= fit.escapeChance(space: space, zone: zone, tired: tired) { tape.stopped += 1 }
        }
        return CollegeAssignment(roleName: PlayerRole.runFit.name, unit: "linebacker run fits", reps: reps,
                                 wins: tape.stopped, primaryWins: tape.early, supportingWins: 0, linebackerRuns: tape)
    }

    func reading(recognitionOnly: Bool) -> CollegeAssignment.Reading {
        guard contacts > 0 else { return .init(center: 66, variance: 1_000_000) }
        let count = Double(contacts)
        // A point of recognition moves first contact by 0.025 * 0.45 yards;
        // opponents' strides contribute Uniform(0, 3.6) yards of sampling noise.
        let sensitivity = LinebackerRunFit.readPerPoint * LinebackerRunFit.depthPerRead
        let recognition = CollegeAssignment.Reading(center: 66 + depthAdvantage / (sensitivity * count),
                                                    variance: (pow(LinebackerRunFit.strideYards, 2) / 12) / (sensitivity * sensitivity * count))
        if recognitionOnly { return recognition }
        let finish = CollegeAssignment.Reading(center: 66 + (Double(stopped) - expectedStops) / stopSensitivity,
                                               variance: stopVariance / (stopSensitivity * stopSensitivity))
        // Physical stops reflect strength and technique together. Sparse contact
        // film carries little weight against the general personnel file.
        let broad = CollegeAssignment.Reading(center: 66, variance: 40 * 40)
        let read = recognition.combined(with: broad), contact = finish.combined(with: broad)
        return .init(center: (read.center + contact.center) / 2, variance: (read.variance + contact.variance) / 4)
    }

    func finding(reps: Int) -> String { "\(reps) run fits · \(contacts) first contacts" }

    var evidence: [String] {
        guard contacts > 0 else { return ["No individual contact evidence"] }
        return ["Met runner by expected depth · \(early)/\(contacts)",
                "Stopped at first contact · \(stopped)/\(contacts)",
                "Expected depth accounts for the runner and the lane at first contact."]
    }
}

extension Career {
    mutating func restoreActiveLinebackerTape() {
        guard market?.phase != .camp, var board = draft else { return }
        var changed = false
        for i in board.board.indices {
            let player = board.board[i]
            guard player.teamID == nil, player.athlete.position == .lb, player.collegeAssignments != nil,
                  player.assignment(for: .runFit) == nil, let school = CollegeProgram.all.first(where: { $0.name == player.school }) else { continue }
            board.board[i].collegeAssignments?.append(LinebackerRunTape.assignment(for: player.scoutedAthlete, school: school, snaps: player.collegeSnaps))
            changed = true
        }
        if changed { draft = board }
    }
}
