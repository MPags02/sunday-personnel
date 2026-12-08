import XCTest
@testable import PersonnelCore

final class PlayoffNewsTests: XCTestCase {
    /// A clinch or an elimination is announced once, in the week it is settled, and the final field agrees with it.
    func testRaceNewsIsAnnouncedOnceAndAgreesWithTheFinalField() throws {
        var game = Career(seed: 783)
        try game.acceptJob(game.openings[1])
        XCTAssertNil(game.playoffNews(for: 0), "nothing is settled before a game is played")
        var announced: [Int: [String]] = [:]
        while game.week < 19 {
            try game.advanceWeek()
            for club in game.clubs.indices {
                if let news = game.playoffNews(for: club) { announced[club, default: []].append(news) }
            }
        }
        XCTAssertFalse(announced.isEmpty, "a full season settles at least one race before the last week")
        let field = Set((0..<2).flatMap { PlayoffPicture(schedule: game.schedule, conference: $0).seeds })
        for (club, lines) in announced {
            XCTAssertEqual(Set(lines).count, lines.count, "club \(club) heard the same news twice: \(lines)")
            if lines.contains(where: { $0.hasPrefix("Eliminated") }) {
                XCTAssertFalse(field.contains(club), "an eliminated club reached the field")
                XCTAssertEqual(lines.last?.hasPrefix("Eliminated"), true)
            } else {
                XCTAssertTrue(field.contains(club), "a club that clinched missed the field")
            }
        }
        // The regular season is over: the field itself is the news now.
        XCTAssertNil(game.playoffNews(for: field.first ?? 0))
    }

    /// After a playoff round each club that played hears how it went, and a winner hears who is next.
    func testPlayoffRoundNewsNamesTheResultAndTheNextOpponent() throws {
        var game = Career(seed: 783)
        try game.acceptJob(game.openings[1])
        while game.week < 19 { try game.advanceWeek() }
        XCTAssertNil(game.playoffRoundNews(for: 0), "no playoff game has been played yet")
        try game.advanceWeek()
        let round = game.schedule.filter { $0.week == 19 }
        XCTAssertFalse(round.isEmpty)
        for fixture in round {
            let winner = try XCTUnwrap(fixture.winner)
            let loser = fixture.home == winner ? fixture.away : fixture.home
            let won = try XCTUnwrap(game.playoffRoundNews(for: winner))
            let next = try XCTUnwrap(game.schedule.first { $0.week == 20 && $0.includes(winner) })
            let rival = game.clubs[next.home == winner ? next.away : next.home].name
            XCTAssertTrue(won.hasPrefix("Won the wild card"), won)
            XCTAssertTrue(won.contains(rival), won)
            let lost = try XCTUnwrap(game.playoffRoundNews(for: loser))
            XCTAssertTrue(lost.contains("Lost wild card"), lost)
            XCTAssertTrue(lost.contains(game.clubs[winner].name), lost)
        }
        // A club that had the bye, or missed the field, played no game and hears nothing.
        let played = Set(round.flatMap { [$0.home, $0.away] })
        for club in game.clubs.indices where !played.contains(club) { XCTAssertNil(game.playoffRoundNews(for: club)) }
    }

    /// A multi-week advance stops when the GM's race is settled and after each of his playoff games.
    func testMultiweekAdvanceStopsOnRaceNews() throws {
        var game = Career(seed: 783)
        let club = game.openings[1]
        try game.acceptJob(club)
        var prefs = AdvancePreferences()
        prefs.starterInjury = false
        prefs.tradeCalls = false
        game.advancePreferences = prefs
        var stops = 0
        while game.week < 19 {
            let from = game.week
            try game.advance(to: 19)
            XCTAssertGreaterThan(game.week, from)
            if game.week < 19, game.calendarEvents?.contains(where: { $0.subject == .playoffs }) == true {
                stops += 1
                XCTAssertEqual(game.calendarEvents?.first { $0.subject == .playoffs }?.detail, game.playoffNews(for: club))
            }
            XCTAssertLessThan(stops, 20)
        }
        XCTAssertEqual(game.week, 19)
    }
}
