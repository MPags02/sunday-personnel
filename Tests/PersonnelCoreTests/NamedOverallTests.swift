import XCTest
@testable import PersonnelCore

/// Outside stats, play-by-play and box scores, a player named on a GM screen carries the GM club's overall (#260).
final class NamedOverallTests: XCTestCase {
    private func league() throws -> (Career, Int) {
        var game = Career(seed: 260_001)
        let user = game.openings[0]
        try game.acceptJob(user)
        return (game, user)
    }

    func testARivalDepthNoteNamesBothPlayersWithTheGMsReadAndKeepsTheFiledNote() throws {
        var (game, user) = try league()
        let rival = try XCTUnwrap(game.clubs.map(\.id).first { $0 != user })
        let pair = Array(game.clubs[rival].depth(at: .wr).prefix(2))
        let filed = "2027 · WR · \(pair[0].name) earned a starting job ahead of \(pair[1].name). Preseason work put him ahead."
        let decision = OpeningDepthDecision(year: 2027, starter: pair[0].id, reserve: pair[1].id, detail: filed, basis: .preseason)
        game.openingDepthReports = [rival: [decision]]
        let note = game.openingDepthNote(decision)
        XCTAssertTrue(note.contains("\(game.inlineNameWithOverall(pair[0], observer: user)) earned a starting job ahead of " +
                                    game.inlineNameWithOverall(pair[1], observer: user)))
        // A rival player shows the GM staff's range, which never splits on a wrapped line.
        XCTAssertTrue(note.contains("\u{2060}–\u{2060}"))
        XCTAssertEqual(game.openingDepthReports?[rival]?.first?.detail, filed)
        let report = try XCTUnwrap(game.clubReport(rival).first { $0.title == "Opening depth chart" })
        XCTAssertEqual(report.lines, [note])
        // Without a GM there is no observer, so the filed note stands.
        game.userClub = nil
        XCTAssertEqual(game.openingDepthNote(decision), filed)
    }

    func testTheGMsOwnStartersShowAnExactOverallInThePassingOutlook() throws {
        let (game, user) = try league()
        let environment = game.passingEnvironment(for: user)
        let line = try XCTUnwrap(environment.notes.first { $0.hasPrefix("Starting tackles · ") })
        for tackle in game.clubs[user].depth(at: .ot).filter({ $0.weeksOut == 0 }).prefix(2) {
            let named = game.inlineNameWithOverall(tackle, observer: user)
            XCTAssertTrue(line.contains(named), line)
            XCTAssertFalse(named.contains("–"))
        }
    }

    func testTheAvailabilityLinesNameInjuredPlayersAndTheirCoverWithTheGMsRead() throws {
        var (game, user) = try league()
        let rival = try XCTUnwrap(game.clubs.map(\.id).first { $0 != user })
        let slot = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.position == .rb })
        game.clubs[rival].players[slot].weeksOut = 3
        let hurt = game.clubs[rival].players[slot]
        let lines = try XCTUnwrap(game.clubReport(rival).first { $0.title == "Availability" }?.lines)
        XCTAssertTrue(lines.contains { $0.hasPrefix("RB \(game.inlineNameWithOverall(hurt, observer: user)) · out 3 wk.") })
    }

    func testWireLinesNameTheirPlayersWithTheGMsReadWhenShownAndKeepTheFiledText() throws {
        var (game, user) = try league()
        let rival = try XCTUnwrap(game.clubs.map(\.id).first { $0 != user })
        let player = try XCTUnwrap(game.clubs[rival].depth(at: .edge).first)
        let own = try XCTUnwrap(game.clubs[user].depth(at: .qb).first)
        let filed = "\(game.clubs[rival].name) retained \(player.name) · 3 yrs. \(own.name) watched."
        game.market?.newsYear = game.year
        game.market?.appendNews(filed, clubs: [rival], players: [player.id, own.id])
        let entry = try XCTUnwrap(game.market?.transactionSeasons?[game.year]?.last)
        let shown = game.wireLine(entry)
        XCTAssertTrue(shown.contains(game.inlineNameWithOverall(player, observer: user)))
        XCTAssertTrue(shown.contains("\u{2060}–\u{2060}"))
        let exact = game.inlineNameWithOverall(own, observer: user)
        XCTAssertTrue(shown.contains(exact))
        XCTAssertFalse(exact.contains("–"))
        XCTAssertEqual(entry.summary, filed)
        XCTAssertEqual(game.market?.news.last, filed)
        // The briefing borrows the transaction file's player ids for the same line.
        XCTAssertEqual(game.briefingWire.last, shown)
        XCTAssertEqual(game.briefingWire(limit: 1), [shown])
        XCTAssertTrue(game.briefingWire(limit: 0).isEmpty)
        let later = "The club opened its staff search."
        game.market?.appendNews(later)
        XCTAssertEqual(game.briefingWire(limit: 2), [shown, later])
        XCTAssertEqual(game.briefingWire(limit: 2), Array(game.briefingWire.suffix(2)))
        // Showing it twice never adds a second overall.
        XCTAssertEqual(game.wireLine(shown, players: entry.playerIDs), shown)
        // A line with no recorded players shows as filed.
        XCTAssertEqual(game.wireLine(filed, players: nil), filed)

        let followUp = "\(own.name) was back on the roster. Unknown Player was released."
        let missingPlayer = Int.max
        let others = [
            LeagueTransaction(phase: .season, week: 2, summary: followUp, playerIDs: [own.id, missingPlayer]),
            LeagueTransaction(phase: .season, week: 3, summary: shown, playerIDs: entry.playerIDs),
            LeagueTransaction(phase: .season, week: 4, summary: filed),
            LeagueTransaction(phase: .season, week: 5, summary: followUp, playerIDs: [own.id, missingPlayer])
        ]
        let selectedSeason = [entry] + others
        var duplicate = own
        duplicate.name = "Earlier Player File"
        game.market?.freeAgents.append(duplicate)
        XCTAssertEqual(game.wireLines(selectedSeason), selectedSeason.map(game.wireLine))
        XCTAssertEqual(game.wireLines(selectedSeason).first, shown, "The roster supplies the name when an old market entry shares its ID.")
        let newestFirst = selectedSeason.reversed()
        XCTAssertEqual(game.wireLines(newestFirst, checkingCancellation: {}), newestFirst.map(game.wireLine))

        game.userClub = nil
        XCTAssertEqual(game.wireLines(selectedSeason), selectedSeason.map(\.summary))
        var checks = 0
        XCTAssertThrowsError(try game.wireLines(newestFirst, checkingCancellation: {
            checks += 1
            if checks == 3 { throw CancellationError() }
        })) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }
}
