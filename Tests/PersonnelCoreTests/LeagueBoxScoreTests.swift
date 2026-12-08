import XCTest
@testable import PersonnelCore

final class LeagueBoxScoreTests: XCTestCase {
    func testEveryOtherRegularSeasonGameOpensABoxScoreThatMatchesItsResult() throws {
        var game = Career(seed: 504)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        try game.advanceWeek()
        try game.advanceWeek()

        let played = game.schedule.filter { $0.week <= 2 && $0.played && !$0.includes(user) }
        XCTAssertFalse(played.isEmpty)
        for fixture in played {
            let saved = try XCTUnwrap(game.leagueBoxScore(year: game.year, fixture: fixture.id))
            XCTAssertEqual(saved.result.home, fixture.home)
            XCTAssertEqual(saved.result.away, fixture.away)
            XCTAssertEqual(saved.result.homePoints, fixture.homeScore)
            XCTAssertEqual(saved.result.awayPoints, fixture.awayScore)
            let book = try XCTUnwrap(saved.book.read())
            XCTAssertEqual(book.totals.first { $0.label == BoxStat.points.rawValue }?.home, fixture.homeScore)
            for side in [book.away, book.home] {
                XCTAssertTrue(side.contains { $0.line.attempts > 0 })
                // Catches and passing yards agree across the passers and receivers of one side.
                XCTAssertEqual(side.reduce(0) { $0 + $1.line.completions }, side.reduce(0) { $0 + $1.line.catches })
                XCTAssertEqual(side.reduce(0) { $0 + $1.line.passYards }, side.reduce(0) { $0 + $1.line.receivingYards })
                XCTAssertTrue(side.allSatisfy { !$0.name.hasPrefix("Player #") })
            }
            // Each side's season totals so far hold at least what this game filed.
            for player in book.away + book.home {
                let season = try XCTUnwrap(game.statistics[player.id])
                XCTAssertGreaterThanOrEqual(season.catches, player.line.catches)
            }
        }
        XCTAssertNil(game.leagueBoxScore(year: game.year, fixture: 9_999))
    }
}
