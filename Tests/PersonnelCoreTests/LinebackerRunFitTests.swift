import XCTest
@testable import PersonnelCore

final class LinebackerRunFitTests: XCTestCase {
    func testHeldWrapBoundsTravelFromStrengthInBothRunFinishes() {
        let defender = Skills(power: 66, speed: 66, technique: 66, awareness: 66, hands: 66, stamina: 66)
        func travel(runnerPower: Double) -> [Double] {
            let fit = LinebackerRunFit(runnerAwareness: 66, runnerPower: runnerPower, defender: defender)
            return [
                fit.carryThroughContact(space: 0.5, stride: 0.5, angle: 0.5, tired: 0.1).gained,
                fit.carryAfterContact(space: 0.5, stride: 0.5, angle: 0.5, tired: 0.1),
            ]
        }
        let even = travel(runnerPower: 66)
        let stronger = travel(runnerPower: 90)
        let weaker = travel(runnerPower: 42)
        XCTAssertEqual(even[0], 1.7, accuracy: 0.0001)
        XCTAssertEqual(even[1], 1.8 * log(2) - 0.1, accuracy: 0.0001)
        for index in even.indices {
            XCTAssertEqual(stronger[index] - even[index], 0.288, accuracy: 0.0001)
            XCTAssertEqual(even[index] - weaker[index], 0.288, accuracy: 0.0001)
        }
    }

    func testRunFitFilmUsesContactSampleAndLeavesUnobservedSkillsOpen() throws {
        var game = Career(seed: 49901)
        try game.acceptJob(23)
        let role = PlayerRole.runFit
        let candidates = try XCTUnwrap(game.draft).board.filter { $0.athlete.position == .lb }.sorted {
            ($0.assignment(for: role)?.linebackerRuns?.contacts ?? 0) < ($1.assignment(for: role)?.linebackerRuns?.contacts ?? 0)
        }
        let thin = try XCTUnwrap(candidates.first), substantial = try XCTUnwrap(candidates.last)
        let count = try XCTUnwrap(game.draft?.remainingVisits)
        let random = game.random
        var widths: [Int] = []
        for p in [thin, substantial] {
            let file = try XCTUnwrap(p.assignment(for: role)), tape = try XCTUnwrap(file.linebackerRuns)
            XCTAssertGreaterThan(tape.contacts, 0)
            XCTAssertLessThanOrEqual(tape.contacts, file.reps)
            XCTAssertTrue(p.individualRatings(observer: 23).allSatisfy { $0.low == nil && $0.high == nil })
            let coverage = try XCTUnwrap(p.scoutingAssignments.first { $0.roleName == role.name })
            XCTAssertEqual(coverage.firstLook, ["Play recognition"])
            let oldMan = p.scoutingEstimate(observer: 23, role: PlayerRole.options(at: .lb)[0])
            try game.scout(p.id, method: .film, roleName: role.name)
            let seen = try XCTUnwrap(game.draft?.board.first { $0.id == p.id })
            XCTAssertEqual(seen.scoutingBrief(for: role, observer: 23).question,
                           "Can he wrap up the runner when he fills the gap?")
            XCTAssertEqual(oldMan, seen.scoutingEstimate(observer: 23, role: PlayerRole.options(at: .lb)[0]))
            let measured = seen.individualRatings(observer: 23).filter { $0.low != nil }
            XCTAssertEqual(measured.map(\.label), ["Play recognition"])
            let read = try XCTUnwrap(measured.first)
            XCTAssertTrue(read.evidence.contains("\(tape.contacts) first contacts"))
            widths.append(try XCTUnwrap(read.high) - XCTUnwrap(read.low))
            let visit = try XCTUnwrap(seen.visits.first)
            XCTAssertEqual(visit.finding, "\(file.reps) run fits · \(tape.contacts) first contacts")
            XCTAssertTrue(visit.report.contains("Stopped at first contact · \(tape.stopped)/\(tape.contacts)"))
            XCTAssertThrowsError(try game.scout(p.id, method: .film, roleName: role.name))
        }
        XCTAssertGreaterThan(widths[0], widths[1])
        XCTAssertGreaterThan(widths[1], 0)
        XCTAssertEqual(game.draft?.remainingVisits, count - 2)
        try game.scout(substantial.id, method: .workout)
        let crossCheck = try XCTUnwrap(game.draft?.board.first { $0.id == substantial.id }).individualRatings(observer: 23)
        XCTAssertNotNil(crossCheck.first { $0.label == "Play strength" }?.low)
        XCTAssertNil(crossCheck.first { $0.label == "Coverage technique" }?.low)
        XCTAssertEqual(game.random, random)
    }

    func testChartSharesRecognitionAndContactRulesWithoutSeparatingStrengthFromTechnique() throws {
        var random = RandomSource(seed: 7190)
        let p = try XCTUnwrap(DraftOffice(year: 2028, random: &random).board.first { $0.athlete.position == .lb })
        let school = try XCTUnwrap(CollegeProgram.all.first { $0.name == p.school })
        func tape(awareness: Double, power: Double, technique: Double) throws -> LinebackerRunTape {
            var a = p.athlete
            a.skills.awareness = awareness
            a.skills.power = power
            a.skills.technique = technique
            return try XCTUnwrap(LinebackerRunTape.assignment(for: a, school: school, snaps: 950).linebackerRuns)
        }
        let slow = try tape(awareness: 35, power: 40, technique: 40)
        let early = try tape(awareness: 95, power: 40, technique: 40)
        let strong = try tape(awareness: 95, power: 95, technique: 95)
        XCTAssertEqual(slow.contacts, early.contacts)
        XCTAssertEqual(early.early, strong.early)
        XCTAssertGreaterThan(early.depthAdvantage, slow.depthAdvantage)
        XCTAssertGreaterThanOrEqual(strong.stopped, early.stopped)
        XCTAssertEqual(try tape(awareness: 66, power: 48, technique: 84), try tape(awareness: 66, power: 84, technique: 48))
        XCTAssertFalse(PlayerRole.options(at: .cb).contains { $0.chartsRunFits })
        XCTAssertFalse(PlayerRole.options(at: .s).contains { $0.chartsRunFits })
    }

    func testExistingActiveClassGainsOnlyMissingRunInventories() throws {
        var game = Career(seed: 49901)
        try game.acceptJob(23)
        let i = try XCTUnwrap(game.draft?.board.firstIndex { $0.athlete.position == .lb })
        let original = try XCTUnwrap(game.draft?.board[i])
        game.draft?.board[i].collegeAssignments?.removeAll { $0.roleName == PlayerRole.runFit.name }
        let missing = game.draft?.board[i]
        var camp = game
        camp.market?.phase = .camp
        camp.restoreActiveLinebackerTape()
        XCTAssertEqual(camp.draft?.board[i], missing)
        let rng = game.random
        game.restoreActiveLinebackerTape()
        game.restoreActiveLinebackerTape()
        XCTAssertEqual(game.random, rng)
        XCTAssertEqual(game.draft?.board[i], original)
        game.draft?.board[i].collegeAssignments = nil
        game.restoreActiveLinebackerTape()
        XCTAssertFalse(game.draft!.board[i].scoutingAssignments.contains { $0.roleName == PlayerRole.runFit.name })
        XCTAssertThrowsError(try game.scout(original.id, method: .film, roleName: PlayerRole.runFit.name))
    }
}
