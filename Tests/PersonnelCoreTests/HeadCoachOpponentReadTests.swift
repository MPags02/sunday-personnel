import XCTest
@testable import PersonnelCore

/// #489: Evaluation sharpens the weekly film read of the opponent. The film-prior approach and this test's
/// shape come from Codex's review branch for the same issue.
final class HeadCoachOpponentReadTests: XCTestCase {
    func testAnOrdinaryStaffKeepsTheNeutralPriorAndBetterEvaluatorsTrustTheirFilmSooner() throws {
        var coordinator = try XCTUnwrap(Career(seed: 48_931).staffOffice?.staffs[0].first { $0.role == .defense })
        var head = try XCTUnwrap(Career(seed: 48_931).staffOffice?.staffs[0].first { $0.role == .head })
        coordinator.evaluation = 70
        head.evaluation = 70
        XCTAssertEqual(coordinator.gameFilmPrior(20, assistedBy: head), 20, accuracy: 1e-9)
        XCTAssertEqual(coordinator.gameFilmPrior(35, assistedBy: nil), 35, accuracy: 1e-9)
        head.evaluation = 94
        let helped = coordinator.gameFilmPrior(20, assistedBy: head)
        XCTAssertLessThan(helped, 20)
        coordinator.evaluation = 94
        let sharp = coordinator.gameFilmPrior(20, assistedBy: head)
        XCTAssertLessThan(sharp, helped)
        XCTAssertEqual(sharp, 16, accuracy: 1e-9)
        coordinator.evaluation = 46
        head.evaluation = 46
        XCTAssertEqual(coordinator.gameFilmPrior(20, assistedBy: head), 24, accuracy: 1e-9)
    }

    func testHeadCoachAndCoordinatorEachMoveTheReadOfAnObservedTendency() throws {
        var career = Career(seed: 48_931)
        let head = try XCTUnwrap(career.staffOffice?.staffs[0].firstIndex { $0.role == .head })
        let coordinator = try XCTUnwrap(career.staffOffice?.staffs[0].firstIndex { $0.role == .defense })
        let first = OffensiveCallFilm.firstDown(twoTightEnds: true)
        let second = OffensiveCallFilm.situation(down: 2, distance: 10, twoTightEnds: true)
        typealias Count = OffensiveCallFilm.Count
        career.callFilm = [
            1: OffensiveCallFilm(year: career.year, calls: [first: Count(passes: 20, plays: 40), second: Count(passes: 5, plays: 6)]),
            2: OffensiveCallFilm(year: career.year, calls: [first: Count(passes: 20, plays: 40), second: Count(passes: 40, plays: 100)]),
        ]
        career.staffOffice?.staffs[0][head].evaluation = 46
        career.staffOffice?.staffs[0][coordinator].evaluation = 46
        let little = career.weeklyPlan(for: 0, against: 1).team.plan
        career.staffOffice?.staffs[0][head].evaluation = 94
        let more = career.weeklyPlan(for: 0, against: 1).team.plan
        career.staffOffice?.staffs[0][coordinator].evaluation = 94
        let most = career.weeklyPlan(for: 0, against: 1).team.plan
        // The opponent throws far more than the league in this spot; a sharper staff believes it on less film.
        XCTAssertGreaterThan(try XCTUnwrap(more.opponentPassingDowns?[second]), try XCTUnwrap(little.opponentPassingDowns?[second]))
        XCTAssertGreaterThan(try XCTUnwrap(most.opponentPassingDowns?[second]), try XCTUnwrap(more.opponentPassingDowns?[second]))
        // The read of the opponent's players is the scouting director's work and does not move.
        XCTAssertEqual(little.opponentRead, most.opponentRead)
        career.callFilm = nil
        XCTAssertNil(career.weeklyPlan(for: 0, against: 1).team.plan.opponentPassingDowns)
    }
}
