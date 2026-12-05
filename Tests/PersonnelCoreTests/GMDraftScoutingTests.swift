import XCTest
@testable import PersonnelCore

final class GMDraftScoutingTests: XCTestCase {
    func testASharperDirectorImprovesTheUnvisitedBoardAndRoleReads() throws {
        var career = Career(seed: 42601)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        let board = try XCTUnwrap(career.draft)
        let sharp = try appointDirector(in: career, club: club, evaluation: 93)
        let weak = try appointDirector(in: career, club: club, evaluation: 46)
        var sharpError = 0, weakError = 0, reads = 0
        for prospect in board.board.prefix(150) where prospect.visits.isEmpty {
            let overall = sharp.draftScoutingEstimate(of: prospect, observer: club)
            let other = weak.draftScoutingEstimate(of: prospect, observer: club)
            sharpError += abs(overall.midpoint - prospect.scoutedAthlete.grade)
            weakError += abs(other.midpoint - prospect.scoutedAthlete.grade)
            XCTAssertLessThan(overall.uncertainty, other.uncertainty)
            XCTAssertEqual(sharp.draftMarketLine(for: prospect, observer: club).range, "\(overall.low)–\(overall.high)")
            let role = prospect.evaluationRole(in: career.clubs[club].plan)
            let sharpRole = sharp.draftScoutingEstimate(of: prospect, observer: club, role: role)
            let weakRole = weak.draftScoutingEstimate(of: prospect, observer: club, role: role)
            XCTAssertLessThan(sharpRole.uncertainty, weakRole.uncertainty)
            reads += 1
        }
        XCTAssertGreaterThan(reads, 100)
        XCTAssertLessThan(sharpError, weakError)
    }

    func testFiledFilmRetainsTheSameRangeWithANewDirectorAndAfterAClubSwitch() throws {
        var career = Career(seed: 42602)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        let other = try XCTUnwrap(career.clubs.first(where: { $0.id != club })?.id)
        let board = try XCTUnwrap(career.draft)
        let prospect = try XCTUnwrap(board.board.first {
            $0.athlete.position == .wr && $0.collegeAssignments?.contains(where: { $0.reps > 0 }) == true
        })
        let studied = try XCTUnwrap(prospect.collegeAssignments?.first(where: { $0.reps > 0 })?.roleName)
        let role = try XCTUnwrap(PlayerRole.options(at: .wr).first(where: { $0.name == studied }))
        let unread = try XCTUnwrap(PlayerRole.options(at: .wr).first(where: { $0.name != studied }))
        try career.scout(prospect.id, method: .film, roleName: studied)
        let filed = try XCTUnwrap(career.draft?.board.first(where: { $0.id == prospect.id }))
        let prior = filed.scoutingEstimate(observer: club, role: role)
        let sharp = try appointDirector(in: career, club: club, evaluation: 93)
        let weak = try appointDirector(in: career, club: club, evaluation: 46)
        XCTAssertEqual(sharp.draftScoutingEstimate(of: filed, observer: club, role: role), prior)
        XCTAssertEqual(weak.draftScoutingEstimate(of: filed, observer: club, role: role), prior)
        XCTAssertEqual(sharp.draftScoutingEstimate(of: filed, observer: club), filed.scoutingEstimate(observer: club))
        XCTAssertLessThan(sharp.draftScoutingEstimate(of: filed, observer: club, role: unread).uncertainty,
                          weak.draftScoutingEstimate(of: filed, observer: club, role: unread).uncertainty)
        XCTAssertEqual(sharp.draftScoutingEstimate(of: filed, observer: other, role: role),
                       sharp.draftScoutingEstimate(of: prospect, observer: other, role: role))
        let incomingView = filed.collegeCopy(for: other, previous: club)
        var moved = filed
        moved.openScoutingFile(for: other, previous: club)
        XCTAssertTrue(incomingView.visits.isEmpty)
        XCTAssertEqual(sharp.draftScoutingEstimate(of: moved, observer: club, role: role), prior)
    }

    private func appointDirector(in career: Career, club: Int, evaluation: Int) throws -> Career {
        var updated = career
        let office = try XCTUnwrap(career.staffOffice)
        let index = try XCTUnwrap(office.staffs[club].firstIndex(where: { $0.role == .scouting }))
        updated.staffOffice?.staffs[club][index].evaluation = evaluation
        return updated
    }
}
