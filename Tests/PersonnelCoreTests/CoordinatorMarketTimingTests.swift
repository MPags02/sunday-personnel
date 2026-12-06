import XCTest
@testable import PersonnelCore

final class CoordinatorMarketTimingTests: XCTestCase {
    func testASuccessfulJobsReplacementDoesNotInheritItsInterview() throws {
        let career = Career(seed: 73153)
        var office = try XCTUnwrap(career.staffOffice)
        let before = office.staffs
        let order = [6, 8, 23]
        let original = try XCTUnwrap(office.seasonCoordinator(.offense, clubs: order, startingAt: 1, before: before))
        XCTAssertEqual(original.0, 8)
        XCTAssertTrue(office.promote(original.1.id, from: 8, to: 7, year: career.year))
        let replacement = try XCTUnwrap(office.staffs[8].first { $0.role == .offense })
        XCTAssertNotEqual(replacement.id, original.1.id)
        let next = try XCTUnwrap(office.seasonCoordinator(.offense, clubs: order, startingAt: 1, before: before))
        XCTAssertEqual(next.0, 23)
        XCTAssertEqual(next.1.id, before[23].first { $0.role == .offense }?.id)
        XCTAssertNil(office.seasonCoordinator(.offense, clubs: [8], startingAt: 0, before: before))
        XCTAssertEqual(office.seasonCoordinator(.defense, clubs: [8], startingAt: 0, before: before)?.1.id,
                       before[8].first { $0.role == .defense }?.id)
        office.budgets[3] = 0
        let snapshot = office
        XCTAssertFalse(office.promote(next.1.id, from: next.0, to: 3, year: career.year))
        XCTAssertEqual(office, snapshot)
    }

    func testRealSpringHiresOnlyIncumbentsFromTheFinishingStaffForThatInterview() throws {
        // The check needs a spring in which a rival promotes a coordinator to head coach. Not every league has one,
        // so take the first career that does.
        var found: (before: StaffOffice, after: StaffOffice, promotions: [CoachAppointment])?
        for seed: UInt64 in 73153...73164 where found == nil {
            var game = Career(seed: seed)
            try game.acceptJob(game.openings[0])
            while !game.seasonEnded { try game.advanceWeek() }
            let before = try XCTUnwrap(game.staffOffice)
            try game.openRetention()
            let after = try XCTUnwrap(game.staffOffice)
            let jobs = Array((after.appointments ?? []).dropFirst(before.appointments?.count ?? 0))
            let promotions = jobs.filter { $0.role == .head && $0.previousClub != nil }
            if !promotions.isEmpty { found = (before, after, promotions) }
        }
        let (before, after, promotions) = try XCTUnwrap(found, "No spring promoted a coordinator to head coach.")
        for move in promotions {
            let source = try XCTUnwrap(move.previousClub)
            let employee = try XCTUnwrap(before.staffs[source].first { $0.id == move.person })
            XCTAssertTrue([StaffRole.offense, .defense].contains(employee.role))
            XCTAssertLessThanOrEqual(after.payroll(at: move.club), after.budgets[move.club])
            XCTAssertLessThanOrEqual(after.payroll(at: source), after.budgets[source])
        }
    }
}
