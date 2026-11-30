import XCTest
@testable import PersonnelCore

final class StaffPlayoffRecordTests: XCTestCase {
    func testTitleAndLossBelongToThePeopleWhoWorkedEachRound() throws {
        var career = Career(seed: 12)
        let home = career.openings[0], away = (home + 1) % 32, other = (home + 2) % 32
        try career.acceptJob(home)
        career.staffOffice?.budgets[home] = 40_000
        let former = try XCTUnwrap(career.staffMember(.offense, club: home))
        let candidate = try XCTUnwrap(career.staffOffice?.candidates.first { $0.role == .offense })
        func win(_ week: Int, _ opponent: Int) -> Fixture {
            Fixture(id: week, week: week, home: home, away: opponent, homeScore: 21, awayScore: 10)
        }

        career.staffOffice?.creditPlayoffGame(win(18, away))
        career.staffOffice?.creditPlayoffGame(Fixture(id: 19, week: 19, home: home, away: away))
        XCTAssertNil(career.staffMember(.head, club: home)?.playoffRecord)
        career.staffOffice?.creditPlayoffGame(win(20, other))
        career.staffOffice?.creditPlayoffGame(win(21, other))
        try career.hire(candidate.id, for: .offense)
        career.staffOffice?.creditPlayoffGame(win(22, away))
        let head = try XCTUnwrap(career.staffMember(.head, club: home))
        XCTAssertEqual(head.playoffRecord?.summary, "Playoffs 3–0 · 1 championship")
        XCTAssertEqual(head.games, 0)
        XCTAssertEqual(career.staffMember(.head, club: away)?.playoffRecord?.summary, "Playoffs 0–1")
        let left = try XCTUnwrap(career.staffOffice?.candidates.first { $0.id == former.id })
        XCTAssertEqual(left.playoffRecord?.summary, "Playoffs 2–0")
        career.market?.phase = .retention
        let replacement = try XCTUnwrap(career.previewStaffHire(.promotion(candidate.id, from: home))?.replacement)
        try career.promoteCoordinator(.offense)
        let promoted = try XCTUnwrap(career.staffMember(.head, club: home))
        XCTAssertEqual(promoted.id, candidate.id)
        XCTAssertTrue(promoted.recordSummary.contains("Playoffs 1–0 · 1 championship"))
        XCTAssertEqual(career.staffMember(.offense, club: home), replacement)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(career)
        XCTAssertEqual(try disk.load(career.id).staffMember(.head, club: home), promoted)
    }

    func testAnOlderCalendarRecoversSettledRoundsOnlyForKnownTenures() throws {
        var career = Career(seed: 12)
        let club = career.openings[0], rival = (club + 1) % 32
        try career.acceptJob(club)
        career.schedule = [Fixture(id: 1, week: 21, home: club, away: rival, homeScore: 20, awayScore: 23),
                           Fixture(id: 2, week: 22, home: rival, away: 31)]
        career.staffOffice?.creditsPlayoffsAsPlayed = nil
        let arrived = try XCTUnwrap(career.staffMember(.offense, club: rival))
        career.staffOffice?.record(arrived, at: rival, from: nil, year: career.year)
        career.restoreStaffRecords()
        career.restoreStaffRecords()
        XCTAssertEqual(career.staffMember(.head, club: club)?.playoffRecord?.summary, "Playoffs 0–1")
        XCTAssertEqual(career.staffMember(.head, club: rival)?.playoffRecord?.summary, "Playoffs 1–0")
        XCTAssertEqual(career.staffMember(.offense, club: rival)?.playoffRecord?.summary, "Earlier playoff results unverified")
        let final = Fixture(id: 3, week: 22, home: rival, away: club, homeScore: 21, awayScore: 10)
        career.staffOffice?.creditPlayoffGame(final)
        XCTAssertEqual(career.staffMember(.offense, club: rival)?.playoffRecord?.summary, "Recorded playoffs 1–0 · 1 championship")
    }
}
