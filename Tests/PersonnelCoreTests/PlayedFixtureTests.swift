import XCTest
@testable import PersonnelCore

final class PlayedFixtureTests: XCTestCase {
    func testLastPlayedFixturePersistsIndependentlyOfOfficeCalendar() throws {
        var career = Career(seed: 11)
        let club = career.openings[0]
        try career.acceptJob(club)
        while career.latestGame == nil { try career.advanceWeek() }
        let played = try XCTUnwrap(career.schedule.last { $0.played && $0.includes(club) })
        let fixture = PlayedFixture.scheduled(year: career.year, week: played.week, fixture: played.id)
        XCTAssertEqual(career.latestGame?.playedFixture, fixture)
        career.market?.phase = .freeAgency
        XCTAssertEqual(career.personnelYear, career.year + 1)
        XCTAssertEqual(career.latestGame?.periodLabel, "2026 · Week \(played.week)")

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        career.latestGame?.playedFixture = nil
        try disk.save(career)
        let loaded = try disk.load(career.id)
        XCTAssertEqual(loaded.latestGame?.playedFixture, fixture)
        try disk.save(loaded)
        XCTAssertEqual(try disk.load(career.id).latestGame?.playedFixture, fixture)
    }

    func testPreseasonUsesTheGameJustPlayedAndRestoresLegacyCamp() throws {
        var career = Career(seed: 64)
        try career.acceptJob(career.openings[0])
        career.market?.phase = .camp
        for number in 1...3 {
            try career.playPreseason()
            XCTAssertEqual(career.latestGame?.playedFixture, .preseason(year: 2027, number: number))
            career.latestGame?.playedFixture = nil
            career.restoreLatestFixture()
            XCTAssertEqual(career.latestGame?.periodLabel, "2027 · Preseason \(number)")
        }
        career.latestGame?.playedFixture = nil
        career.campGamesPlayed = nil
        career.restoreLatestFixture()
        XCTAssertEqual(career.latestGame?.playedFixture, .preseason(year: 2027, number: 3))
        career.latestGame?.playedFixture = nil
        career.preseasonStatistics = nil
        career.restoreLatestFixture()
        XCTAssertEqual(career.latestGame?.periodLabel, "Game date unrecorded")
    }

    func testRepeatedScoreNeedsEvidenceAndUnscheduledGameStaysUndated() throws {
        var career = Career(seed: 11)
        let club = career.openings[0]
        try career.acceptJob(club)
        while career.latestGame == nil { try career.advanceWeek() }
        let actual = try XCTUnwrap(career.schedule.first { $0.played && $0.includes(club) })
        let original = try XCTUnwrap(career.latestGame?.playedFixture)
        career.latestGame?.playedFixture = nil
        var repeatGame = Fixture(id: 999, week: 21, home: actual.home, away: actual.away)
        repeatGame.homeScore = actual.homeScore
        repeatGame.awayScore = actual.awayScore
        career.schedule.append(repeatGame)
        career.restoreLatestFixture()
        XCTAssertEqual(career.latestGame?.playedFixture, original)
        career.latestGame?.playedFixture = nil
        career.filmArchive = []
        career.restoreLatestFixture()
        XCTAssertEqual(career.latestGame?.periodLabel, "Game date unrecorded")
        career.schedule = [repeatGame]
        career.restoreLatestFixture()
        XCTAssertEqual(career.latestGame?.periodLabel, "2026 · Conference finals")
    }
}
