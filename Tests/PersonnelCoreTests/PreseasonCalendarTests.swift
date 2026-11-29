import XCTest
@testable import PersonnelCore

final class PreseasonCalendarTests: XCTestCase {
    private func camp() throws -> Career {
        var game = Career(seed: 387)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        game.week = 23
        game.history = [SeasonFinish(year: game.year, champion: 1, runnerUp: 2, standings: Standings.table(game.schedule))]
        try game.completeCampRoster(for: club)
        return game
    }

    func testFastAndIndividualExhibitionsReachTheSameOpeningDayFromEveryCheckpoint() throws {
        var base = try camp()
        for played in 0...3 {
            var manual = base
            let data = try PropertyListEncoder().encode(base)
            var fast = try PropertyListDecoder().decode(Career.self, from: data)
            if played == 2 { fast.campGamesPlayed = nil } // The latest recorded fixture identifies the older checkpoint.
            XCTAssertEqual(fast.remainingPreseasonGames, 3 - played)
            XCTAssertEqual(fast.campFastForward?.title, played < 3 ? "Sim to opening day" : "Start next season")
            while manual.remainingPreseasonGames > 0 { try manual.playPreseason() }
            try manual.startNextSeason()
            try fast.startNextSeason()
            XCTAssertTrue(fast == manual, "Diverged after \(played) completed exhibitions")
            XCTAssertEqual(fast.campGamesPlayed, 3)
            XCTAssertGreaterThan(fast.preseasonStatistics?.values.reduce(0) { $0 + $1.snaps } ?? 0, 100_000)
            XCTAssertTrue(fast.statistics.isEmpty)
            XCTAssertThrowsError(try fast.startNextSeason())
            XCTAssertTrue(fast == manual)
            if played < 3 { try base.playPreseason() }
        }
    }

    func testExpandedRosterCanFinishCampBeforeTheGMChoosesCuts() throws {
        var fast = try camp()
        let user = try XCTUnwrap(fast.userClub)
        let trial = try XCTUnwrap(fast.market?.freeAgents.removeFirst())
        fast.clubs[user].players.append(trial)
        fast.market?.contracts[trial.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let order = fast.clubs[user].players.map(\.id)
        var manual = fast
        XCTAssertThrowsError(try fast.startNextSeason())
        XCTAssertTrue(fast == manual)
        XCTAssertEqual(fast.campFastForward?.title, "Sim to cutdown")
        try fast.finishPreseason()
        XCTAssertNil(fast.campFastForward)
        XCTAssertEqual(fast.clubs[user].players.map(\.id), order)
        while manual.remainingPreseasonGames > 0 { try manual.playPreseason() }
        XCTAssertTrue(fast == manual)
        try fast.finishPreseason()
        XCTAssertTrue(fast == manual)
        try fast.completeCampRoster(for: user)
        XCTAssertEqual(fast.campFastForward?.title, "Start next season")
        try fast.startNextSeason()
        XCTAssertEqual(fast.week, 1)
        XCTAssertEqual(fast.clubs[user].players.count, 53)
    }

    func testPendingOfferSettlesAfterTheSameRemainingGames() throws {
        var fast = try camp()
        let user = try XCTUnwrap(fast.userClub)
        let target = try XCTUnwrap(fast.market?.freeAgents.first { $0.position == .wr })
        let reserve = try XCTUnwrap(fast.clubs[user].depth(at: .wr).last)
        let offer = try Deal(annual: 1_000, years: 1, guaranteed: 750, shape: .even)
        try fast.makeOffer(to: target.id, deal: offer, releasing: reserve.id)
        var manual = fast
        while manual.remainingPreseasonGames > 0 { try manual.playPreseason() }
        try manual.startNextSeason()
        try fast.startNextSeason()
        XCTAssertTrue(fast == manual)
        XCTAssertTrue(fast.market?.offers.isEmpty == true)
    }
}
