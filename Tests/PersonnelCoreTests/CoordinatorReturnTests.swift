import Foundation
import XCTest
@testable import PersonnelCore

final class CoordinatorReturnTests: XCTestCase {
    func testCoordinatorCanReturnAfterActualServiceButOnlyAtHisFormerClub() throws {
        var game = Career(seed: 51671)
        let source = game.openings[0]
        try game.acceptJob(source)
        try game.advanceWeek()
        var front = try XCTUnwrap(game.staffOffice)
        let coordinator = try XCTUnwrap(front.staffs[source].first { $0.role == .offense })
        XCTAssertEqual(coordinator.coordinatorService?[source], .offense)
        XCTAssertNil(front.staffs[source].first { $0.role == .head }?.coordinatorService)
        let destination = (source + 1) % game.clubs.count
        front.budgets[source] = 30_000
        front.budgets[destination] = 30_000
        XCTAssertTrue(front.promote(coordinator.id, from: source, to: destination, year: game.year))
        XCTAssertNil(front.appointment(.available(coordinator.id, as: .offense), at: source, year: game.year))
        let outsideHead = try XCTUnwrap(front.candidates.first { $0.role == .head })
        front = try XCTUnwrap(front.appointment(.available(outsideHead.id, as: .head), at: destination, year: game.year)).office
        front = try JSONDecoder().decode(StaffOffice.self, from: JSONEncoder().encode(front))
        let available = try XCTUnwrap(front.candidates.first { $0.id == coordinator.id })
        XCTAssertEqual(available.role, .head)
        XCTAssertEqual(front.returningRole(for: available, at: source), .offense)
        XCTAssertNil(front.returningRole(for: available, at: destination))
        XCTAssertNil(front.appointment(.available(coordinator.id, as: .defense), at: source, year: game.year))
        XCTAssertNil(front.appointment(.available(coordinator.id, as: .offense), at: destination, year: game.year))
        game.staffOffice = front
        let head = game.staffMember(.head, club: source)
        let preview = try XCTUnwrap(game.previewStaffHire(.available(coordinator.id, as: .offense)))
        XCTAssertEqual(preview.hire.salary, coordinator.salary)
        XCTAssertLessThan(preview.hire.salary, available.salary)
        try game.hire(available.id, for: .offense)
        XCTAssertEqual(game.staffMember(.head, club: source), head)
        XCTAssertEqual(game.staffMember(.offense, club: source)?.id, available.id)
        XCTAssertEqual(game.staffOffice?.payroll(at: source), preview.payroll)
    }

    func testLegacyReturnNeedsAFiledCoordinatorJobAndStillHasToFitTheBudget() throws {
        var game = Career(seed: 84217)
        let club = game.openings[0]
        try game.acceptJob(club)
        var front = try XCTUnwrap(game.staffOffice)
        let head = try XCTUnwrap(front.candidates.first { $0.role == .head })
        XCTAssertNil(front.returningRole(for: head, at: club))
        var charted = head
        var calls = CoordinatorCallRecord(year: 2026, club: club, firstWeek: 4, lastWeek: 4)
        calls.games = 1
        charted.defensiveCallRecords = [calls]
        XCTAssertEqual(front.returningRole(for: charted, at: club), .defense)
        XCTAssertNil(front.returningRole(for: charted, at: club + 1))
        var old = head
        old.role = .defense
        front.record(old, at: club, from: nil, year: 2026)
        front.record(head, at: club + 1, from: club, year: 2026)
        XCTAssertNil(front.returningRole(for: head, at: club))
        front.record(old, at: club, from: nil, year: 2027)
        front.record(head, at: club + 1, from: nil, year: 2028)
        XCTAssertEqual(front.returningRole(for: head, at: club), .defense)
        XCTAssertNil(front.returningRole(for: head, at: club + 1))
        let incumbent = try XCTUnwrap(front.staffs[club].first { $0.role == .defense })
        front.budgets[club] = front.payroll(at: club) - incumbent.salary + head.salary(as: .defense) - 1
        game.staffOffice = front
        let preview = try XCTUnwrap(game.previewStaffHire(.available(head.id, as: .defense)))
        XCTAssertFalse(preview.canHire)
        XCTAssertThrowsError(try game.hire(head.id, for: .defense)) { XCTAssertEqual($0 as? StaffError, .budget) }
        XCTAssertEqual(game.staffOffice, front)
        front.appointments?[2].acting = true
        XCTAssertNil(front.returningRole(for: head, at: club))
    }

    func testFundedReplacementUsesHisCoordinatorPayAndReturnsOnePersonOnly() throws {
        let game = Career(seed: 73153)
        var office = try XCTUnwrap(game.staffOffice)
        let club = 3, destination = 8
        let original = try XCTUnwrap(office.staffs[club].first { $0.role == .defense })
        let available = try XCTUnwrap(office.candidates.firstIndex { $0.role == .head })
        office.candidates[available].coordinatorService = [club: .defense]
        office.candidates[available].teaching = 46
        office.candidates[available].adaptation = 46
        office.candidates[available].evaluation = 46
        let former = office.candidates[available]
        office.budgets[club] = office.payroll(at: club) - original.salary + former.salary(as: .defense)
        office.budgets[destination] = 30_000
        XCTAssertTrue(office.promote(original.id, from: club, to: destination, year: game.year))
        XCTAssertEqual(office.staffs[club].first { $0.role == .defense }?.id, former.id)
        XCTAssertEqual(office.payroll(at: club), office.budgets[club])
        XCTAssertFalse(office.candidates.contains { $0.id == former.id })
        XCTAssertEqual(office.staffs.flatMap { $0 }.filter { $0.id == former.id }.count, 1)
    }
}
