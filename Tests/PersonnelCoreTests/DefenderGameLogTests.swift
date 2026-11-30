import XCTest
@testable import PersonnelCore

final class DefenderGameLogTests: XCTestCase {
    func testGameLineShowsARecordedStopOnAQuietCoverageDay() throws {
        let clubs = Career(seed: 73665).clubs
        var game = try FootballGame(home: clubs[0], away: clubs[1], seed: 137)
        var book = game.finish()
        let player = clubs[0].depth(at: .lb)[0]
        let fixture = Fixture(id: 27, week: 11, home: book.homeID, away: book.awayID)
        var line = PlayerLine()
        line.snaps = 8
        line.coverageCharted = true
        line.interceptionsMade = 0
        line.passBreakups = 0
        line.recordedTackles = TackleLine(solo: 0, withAssist: 1, assists: 0, puntReturnStops: 0)
        func row(_ stat: LeaderStat? = nil, _ position: Position = .lb) throws -> LeaderGameLine {
            book.players[player.id] = line
            let logs = try XCTUnwrap(LeagueGameStats(book, year: 2031, fixture: fixture, homeRoster: [player.id]))
            return try XCTUnwrap(logs.contribution(for: player.id, stat: stat, position: position))
        }
        let held = try row()
        XCTAssertEqual(held.valueLabel(for: nil), "1 recorded tackle · 1 with help")
        XCTAssertEqual(held.gameFacts(for: nil).first?.label, "Recorded tackles")
        XCTAssertEqual(try row(.passesDefended).valueLabel(for: .passesDefended), "0")
        line.recordedTackles = TackleLine(solo: 2, withAssist: 0, assists: 1, puntReturnStops: 0)
        XCTAssertEqual(try row(nil, .s).valueLabel(for: nil), "3 recorded tackles · 1 assist")
        line.passBreakups = 2
        XCTAssertTrue(try row(nil, .cb).valueLabel(for: nil).contains("2"))
        XCTAssertFalse(try row(nil, .cb).valueLabel(for: nil).contains("recorded tackle"))
        line.passBreakups = nil
        line.coverageCharted = nil
        line.interceptionsMade = nil
        line.recordedTackles = nil
        XCTAssertFalse(try row().valueLabel(for: nil).contains("tackle"))
    }
}
