import XCTest
@testable import PersonnelCore

final class StaffHirePreviewTests: XCTestCase {
    func testCoordinatorOfferShowsWhichCoachActuallyCallsPlays() throws {
        var initial = Career(seed: 27)
        let club = initial.openings[0]
        try initial.acceptJob(club)
        initial.staffOffice?.budgets[club] = 40_000
        let candidate = try XCTUnwrap(initial.staffOffice?.candidates.first { $0.role == .offense && $0.attack != initial.clubs[club].plan.offense })
        let head = try XCTUnwrap(initial.staffOffice?.staffs[club].firstIndex { $0.role == .head })
        let route = StaffHireRoute.available(candidate.id, as: .offense)
        for calls in [true, false] {
            var game = initial
            game.staffOffice?.staffs[club][head].callsOffense = calls
            game.refreshScheme(club)
            let before = game
            let preview = try XCTUnwrap(game.previewStaffHire(route))
            XCTAssertEqual(game, before)
            XCTAssertNil(preview.replacement)
            XCTAssertEqual(preview.caller.role, calls ? .head : .offense)
            XCTAssertEqual(preview.hire.salary, candidate.salary)
            try game.hire(candidate.id, for: .offense)
            XCTAssertEqual(game.clubs[club].plan.offense, preview.caller.attack)
            XCTAssertEqual(game.staffOffice?.offensiveCaller(at: club), preview.caller)
            XCTAssertEqual(game.staffOffice?.payroll(at: club), preview.payroll)
            XCTAssertEqual(game.clubs[club].players, before.clubs[club].players)
        }
    }

    func testPromotionQuotesInstalledSalaryAndNamesTheActualReplacement() throws {
        var spring = Career(seed: 11)
        let club = spring.openings[0]
        try spring.acceptJob(club)
        let rival = (club + 1) % spring.clubs.count
        for source in [club, rival] {
            var game = spring
            let coach = try XCTUnwrap(game.staffMember(.defense, club: source))
            let route = StaffHireRoute.promotion(coach.id, from: source)
            if source != club { XCTAssertNil(game.previewStaffHire(route)) }
            game.market?.phase = .retention
            game.staffOffice?.budgets[club] = 40_000
            game.staffOffice?.budgets[source] = 40_000
            let before = try XCTUnwrap(game.staffOffice?.payroll(at: club))
            let preview = try XCTUnwrap(game.previewStaffHire(route))
            let replacement = try XCTUnwrap(preview.replacement)
            XCTAssertTrue(preview.canHire)
            XCTAssertGreaterThan(preview.hire.salary, coach.salary)
            XCTAssertEqual(preview.caller.role, .offense)
            XCTAssertEqual(preview.replacementClub, game.clubs[source].name)
            var blocked = game
            blocked.staffOffice?.budgets[source] = 0
            let blockedPreview = try XCTUnwrap(blocked.previewStaffHire(route))
            XCTAssertEqual(blockedPreview.blockedClub, game.clubs[source].name)
            let blockedBefore = blocked
            XCTAssertThrowsError(try blocked.appointHeadCoach(coach.id, from: source))
            XCTAssertEqual(blocked, blockedBefore)
            try game.appointHeadCoach(coach.id, from: source)
            XCTAssertEqual(game.staffMember(.head, club: club), preview.hire)
            XCTAssertEqual(game.staffMember(.defense, club: source), replacement)
            XCTAssertEqual(game.staffOffice?.payroll(at: club), before + preview.change)
            XCTAssertEqual(game.staffOffice?.offensiveCaller(at: club), preview.caller)
            XCTAssertEqual(game.clubs[club].plan.defense, preview.defensiveCoordinator.defense)
        }
    }
}
