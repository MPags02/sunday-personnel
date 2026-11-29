import XCTest
@testable import PersonnelCore

final class FilmArchiveTests: XCTestCase {
    func testGameBookPreservesBothTeamsAndEveryParticipantAfterAnotherWeek() throws {
        var career = Career(seed: 5931)
        try career.acceptJob(career.openings[0])
        try career.advanceWeek()
        let played = try XCTUnwrap(career.latestGame)
        let entry = try XCTUnwrap(career.filmArchive?.first)
        let book = try XCTUnwrap(entry.gameBook?.read())
        for (id, players) in [(played.awayID, book.away), (played.homeID, book.home)] {
            XCTAssertEqual(Set(players.map(\.id)), Set(played.participants(for: id)))
            for p in players {
                let athlete = try XCTUnwrap(career.clubs[id].players.first { $0.id == p.id })
                XCTAssertEqual(p.name, athlete.name)
                XCTAssertEqual(p.age, athlete.age)
                XCTAssertEqual(p.line, played.players[p.id])
            }
        }
        let points = try XCTUnwrap(book.totals.first { $0.label == BoxStat.points.rawValue })
        XCTAssertEqual(points.away, played.awayPoints)
        XCTAssertEqual(points.home, played.homePoints)
        try career.advanceWeek()
        let encoder = PropertyListEncoder()
        let saved = try encoder.encode(try XCTUnwrap(career.filmArchive?.first))
        let restored = try PropertyListDecoder().decode(FilmEntry.self, from: saved)
        XCTAssertEqual(restored.gameBook?.read(), book)
        var legacy = restored
        legacy.gameBook = nil
        let old = try PropertyListDecoder().decode(FilmEntry.self, from: encoder.encode(legacy))
        XCTAssertNil(old.gameBook)
        XCTAssertEqual(old.plays, entry.plays)
    }

    func testArchiveSeparatesKickDistanceFromGainsAndPreservesMatchupEvidence() throws {
        var career = Career(seed: 211)
        try career.acceptJob(career.openings[0])
        let user = try XCTUnwrap(career.userClub)
        let fixture = try XCTUnwrap(career.schedule.first { $0.includes(user) })
        let tackle = try XCTUnwrap(career.clubs[fixture.home].depth(at: .ot).first)
        let rusher = try XCTUnwrap(career.clubs[fixture.away].depth(at: .edge).first)
        var game = GameRecord(homeID: fixture.home, awayID: fixture.away)
        func event(_ id: Int, _ kind: PlayKind, _ yards: Int) -> PlayEvent {
            PlayEvent(id: id, quarter: 4, seconds: 100 - id, offenseID: fixture.home, down: 3, toGo: 8, spot: 24, kind: kind, yards: yards)
        }
        for i in 0..<3 {
            var play = event(i, .sack, -6)
            play.blockerID = tackle.id
            play.rusherID = rusher.id
            play.pass = PassEvidence(lookedDeep: true, target: nil, routeTime: 3.5, pressureTime: 2.1, actionTime: 2.2,
                                     separated: false, pressured: true, result: .sacked, yards: -6)
            game.events.append(play)
        }
        game.events.append(event(3, .completion, 23))
        game.events.append(event(4, .interception, 0))
        game.events.append(event(5, .punt, 61))
        career.fileGame(game, fixture: fixture)
        let file = try XCTUnwrap(career.archivedGame(for: fixture))
        XCTAssertEqual(file.plays.map(\.id), [2, 3, 4])
        XCTAssertEqual(file.reviewPlayID, 2)
        for token in [tackle.name, rusher.name, "3 charted snaps"] { XCTAssertTrue(file.reviewNote?.contains(token) == true) }
    }
}
