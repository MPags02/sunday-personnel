import XCTest
@testable import PersonnelCore

/// #489: the head coach's Adaptability is his game management, whoever calls the plays.
final class HeadCoachGameManagementTests: XCTestCase {
    func testAnOrdinaryOrUnknownManagerDecidesAsBefore() {
        var plan = StaffPlan(offense: .quick, defense: .press)
        XCTAssertEqual(plan.managementEdge, 0)
        XCTAssertEqual(plan.judgmentEdge, 0)
        XCTAssertEqual(plan.fourthDownJudgment, 0)
        for chance in [0.02, 0.3, 0.5, 0.71, 0.97] { XCTAssertEqual(plan.decided(chance), chance, accuracy: 1e-9) }
        plan.gameManagement = StaffPlan.ordinaryGameManagement
        XCTAssertEqual(plan.decided(0.71), 0.71, accuracy: 1e-9)
    }

    func testASureManagerActsOnHisLeanAndAnUnsureOneDriftsTowardACoinFlip() {
        var sure = StaffPlan(offense: .quick, defense: .press), unsure = sure
        sure.gameManagement = 0.93
        unsure.gameManagement = 0.46
        // The clock is his Adaptability; the judgment of a situation is his Evaluation.
        XCTAssertEqual(sure.decided(0.75), 0.75, accuracy: 1e-9)
        XCTAssertEqual(sure.fourthDownJudgment, 0)
        sure.situationalJudgment = 0.93
        unsure.situationalJudgment = 0.46
        for lean in [0.6, 0.75, 0.9] {
            XCTAssertGreaterThan(sure.decided(lean), lean)
            XCTAssertLessThan(unsure.decided(lean), lean)
            XCTAssertGreaterThan(unsure.decided(lean), 0.5)
            XCTAssertLessThan(sure.decided(1 - lean), 1 - lean)
            XCTAssertGreaterThan(unsure.decided(1 - lean), 1 - lean)
        }
        XCTAssertGreaterThan(sure.fourthDownJudgment, 0)
        XCTAssertLessThan(unsure.fourthDownJudgment, 0)
        XCTAssertLessThan(sure.wastedTimeoutChance, unsure.wastedTimeoutChance)
        XCTAssertGreaterThan(sure.wastedTimeoutChance, 0)
    }

    func testASavedPlanWithoutTheGradeLoadsAsAnOrdinaryManager() throws {
        var plan = StaffPlan(offense: .quick, defense: .press)
        plan.gameManagement = 0.9
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as? [String: Any])
        XCTAssertNotNil(fields.removeValue(forKey: "gameManagement"))
        let older = try JSONDecoder().decode(StaffPlan.self, from: JSONSerialization.data(withJSONObject: fields))
        XCTAssertNil(older.gameManagement)
        XCTAssertEqual(older.managementEdge, 0)
    }

    func testAPoorManagerLosesMoreTimeoutsToThePlayClockAndNoHalfSpendsMoreThanThree() throws {
        let clubs = Career(seed: 64511).clubs
        var lost = [0.46: 0, 0.93: 0]
        for grade in [0.46, 0.93] {
            for seed in 1...48 {
                var home = clubs[seed % 32], away = clubs[(seed + 1) % 32]
                home.plan.gameManagement = grade
                away.plan.gameManagement = grade
                var game = try FootballGame(home: home, away: away, seed: UInt64(seed))
                let record = game.finish()
                var spent: [String: Int] = [:]
                for play in record.events {
                    guard let club = play.timeoutTeam else { continue }
                    if play.quarter <= 4 { spent["\(club)-\(play.quarter <= 2 ? 1 : 2)", default: 0] += 1 }
                    guard play.isPlayClockTimeout else { continue }
                    XCTAssertEqual(club, play.offenseID)
                    let clock = try XCTUnwrap(play.timeoutClock)
                    XCTAssertLessThan(clock, play.seconds)
                    // It never falls inside a two-minute warning or the closing clock work of a half.
                    if play.quarter == 2 || play.quarter == 4 { XCTAssertGreaterThan(clock, 120) }
                }
                XCTAssertLessThanOrEqual(spent.values.max() ?? 0, 3)
                for club in [home.id, away.id] {
                    let decisions = record.coachDecisions(for: club)
                    lost[grade, default: 0] += decisions.playClockTimeouts
                    XCTAssertEqual(decisions.timeouts, record.events.filter { $0.timeoutTeam == club }.count)
                    XCTAssertLessThanOrEqual(decisions.playClockTimeouts, decisions.timeouts)
                    XCTAssertLessThanOrEqual(decisions.converted, decisions.wentForIt)
                    XCTAssertLessThanOrEqual(decisions.wentForIt, decisions.fourthDowns)
                    XCTAssertFalse(decisions.summary.contains("\u{2014}"))
                }
            }
        }
        XCTAssertGreaterThan(try XCTUnwrap(lost[0.46]), try XCTUnwrap(lost[0.93]) * 3 / 2)
        XCTAssertGreaterThan(try XCTUnwrap(lost[0.93]), 0)
    }

    func testTheOffenseLearnsAtItsPlayCallersTeachingPace() throws {
        var career = Career(seed: 64511)
        let club = 5
        let office = try XCTUnwrap(career.staffOffice)
        let caller = try XCTUnwrap(office.offensiveCaller(at: club))
        var paces: [Double] = []
        for teaching in [46, 70, 93] {
            var trial = career
            let index = try XCTUnwrap(trial.staffOffice?.staffs[club].firstIndex { $0.id == caller.id })
            trial.staffOffice?.staffs[club][index].teaching = teaching
            trial.clubs[club].plan.offensiveFamiliarity = 0.5
            trial.practiceInstalledSchemes(for: [club])
            paces.append(try XCTUnwrap(trial.clubs[club].plan.offensiveFamiliarity) - 0.5)
        }
        XCTAssertEqual(paces[1], 0.07, accuracy: 1e-9)
        XCTAssertLessThan(paces[0], paces[1])
        XCTAssertGreaterThan(paces[2], paces[1])
        // Each side of the ball learns from its own teacher at the same pace for the same grade.
        XCTAssertEqual(caller.installStep, caller.defensiveInstallStep)
        career.clubs[club].plan.offensiveFamiliarity = 0.99
        career.practiceInstalledSchemes(for: [club])
        XCTAssertEqual(career.clubs[club].plan.offensiveFamiliarity, 1)
    }

    func testTheWeeklyPlanCarriesTheHeadCoachsAdaptability() throws {
        let career = Career(seed: 64511)
        for fixture in career.schedule where fixture.week == 1 {
            let head = try XCTUnwrap(career.staffOffice?.staffs[fixture.home].first { $0.role == .head })
            let plan = career.weeklyPlan(for: fixture.home, against: fixture.away).team.plan
            XCTAssertEqual(try XCTUnwrap(plan.gameManagement), Double(head.adaptation) / 100, accuracy: 1e-9)
            XCTAssertEqual(try XCTUnwrap(plan.situationalJudgment), Double(head.evaluation) / 100, accuracy: 1e-9)
        }
    }
}
