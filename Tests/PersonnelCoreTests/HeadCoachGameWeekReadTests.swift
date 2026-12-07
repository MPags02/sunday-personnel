import XCTest
@testable import PersonnelCore

/// #489: the head coach's Evaluation sets how well his staff reads opposing players in game week.
final class HeadCoachGameWeekReadTests: XCTestCase {
    private func career(evaluation: Int, club: Int) throws -> Career {
        var career = Career(seed: 48_931)
        let head = try XCTUnwrap(career.staffOffice?.staffs[club].firstIndex { $0.role == .head })
        career.staffOffice?.staffs[club][head].evaluation = evaluation
        return career
    }

    func testTheBestEvaluatorPlansFromTheScoutingFileAndAPoorOneMissesMore() throws {
        let club = 0, rival = 1
        var spreads: [Double] = []
        for evaluation in [93, 70, 46] {
            let league = try career(evaluation: evaluation, club: club)
            let read = league.opponentRead(by: club, of: league.clubs[rival])
            var squares = 0.0, count = 0.0
            for player in league.clubs[rival].players where player.weeksOut == 0 {
                let file = league.staffSkills(of: player, for: club)
                let seen = try XCTUnwrap(read[player.id])
                // One misjudgment moves the whole player, and his stamina is not part of it.
                XCTAssertEqual(seen.power - file.power, seen.technique - file.technique, accuracy: 1e-9)
                XCTAssertEqual(seen.stamina, file.stamina)
                squares += (seen.speed - file.speed) * (seen.speed - file.speed)
                count += 1
            }
            spreads.append((squares / count).squareRoot())
        }
        XCTAssertEqual(spreads[0], 0)
        XCTAssertGreaterThan(spreads[1], 3)
        XCTAssertLessThan(spreads[1], 7)
        XCTAssertGreaterThan(spreads[2], spreads[1] * 1.5)
    }

    func testTheMissIsTheSameEachTimeItIsReadAndChangesByWeekWithoutMovingTheCareer() throws {
        var league = try career(evaluation: 55, club: 0)
        let before = league
        let first = league.opponentRead(by: 0, of: league.clubs[1])
        XCTAssertEqual(first, league.opponentRead(by: 0, of: league.clubs[1]))
        XCTAssertEqual(league, before)
        league.week += 1
        XCTAssertNotEqual(first, league.opponentRead(by: 0, of: league.clubs[1]))
        // Another club's coach reads the same opponent with his own miss.
        XCTAssertNotEqual(first, before.opponentRead(by: 2, of: before.clubs[1]))
    }

    func testTheGMsScreensKeepTheScoutingFileNotTheGamePlanMiss() throws {
        let sharp = try career(evaluation: 93, club: 0), poor = try career(evaluation: 46, club: 0)
        for player in sharp.clubs[1].players.prefix(20) {
            XCTAssertEqual(sharp.staffSkills(of: player, for: 0), poor.staffSkills(of: player, for: 0))
            XCTAssertEqual(sharp.staffGrade(of: player, for: 0), poor.staffGrade(of: player, for: 0))
        }
    }
}
