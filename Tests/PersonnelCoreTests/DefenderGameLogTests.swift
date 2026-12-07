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

final class GameLogFigureTests: XCTestCase {
    func testAGameFilesAColumnPerStatAndLeavesUnfiledFiguresUnknown() throws {
        let clubs = Career(seed: 73665).clubs
        var game = try FootballGame(home: clubs[0], away: clubs[1], seed: 137)
        var book = game.finish()
        let passer = clubs[0].depth(at: .qb)[0]
        let fixture = Fixture(id: 27, week: 11, home: book.homeID, away: book.awayID)
        var line = PlayerLine()
        line.snaps = 60
        line.attempts = 30
        line.completions = 21
        line.passYards = 254
        line.passTD = 2
        line.interceptions = 1
        line.rushes = 3
        line.rushYards = 17
        book.players[passer.id] = line
        let filed = try XCTUnwrap(LeagueGameStats(book, year: 2031, fixture: fixture, homeRoster: [passer.id]))
        let row = try XCTUnwrap(filed.contribution(for: passer.id, stat: nil, position: .qb))
        let columns = GameLogFigure.columns(for: .qb, games: [row])
        XCTAssertEqual(columns.map { $0.text(row.figures[$0]) }, ["21", "30", "254", "2", "1", "17"])
        XCTAssertEqual(Set(columns.map(\.short)).count, columns.count)
        // The same numbers come out of the full box line a filmed game keeps.
        for column in columns { XCTAssertEqual(line.gameLogFigures[column], row.figures[column]) }
        // Pass protection was not charted for him, so that column stays unknown instead of reading zero.
        XCTAssertNil(row.figures[.sacksAllowed])
        XCTAssertEqual(GameLogFigure.sacksAllowed.text(nil), "-")
        XCTAssertEqual([row, row].total(.passYards), 508)
        XCTAssertNil([row, row].total(.sacksAllowed))
        // A leaderboard log without a position opens on the opened statistic's table and marks its column.
        XCTAssertEqual(GameLogFigure.columns(for: nil, stat: .passing, games: [row]), columns)
        XCTAssertTrue(GameLogFigure.columns(for: .wr, stat: .kickReturnYards, games: []).contains(.kickReturnYards))
        XCTAssertEqual(GameLogFigure.sacks.text(1.5), "1.5")
    }
}
