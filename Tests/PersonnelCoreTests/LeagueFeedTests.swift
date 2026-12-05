import XCTest
@testable import PersonnelCore

final class LeagueFeedTests: XCTestCase {
    func testCampHoldoutsFileFeedEntriesForTheirPlayerAndClubThroughReload() throws {
        var game = Career(seed: 387)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        game.week = 23
        game.market?.phase = .camp
        game.history = [SeasonFinish(year: game.year, champion: 1, runnerUp: 2, standings: Standings.table(game.schedule))]
        try game.completeCampRoster(for: user)

        var market = try XCTUnwrap(game.market)
        market.newsYear = game.year + 1
        market.newsWeek = 0
        let cheapDeal = try Deal(annual: 750, years: 3, guaranteed: 0, shape: .even)
        var starter = PlayerLine()
        starter.snaps = 950
        for club in game.clubs {
            for player in club.players {
                market.contracts[player.id] = cheapDeal
                market.extensions[player.id] = nil
                market.lastSeason[player.id] = starter
            }
        }
        game.market = market
        game.openCampHoldouts()

        let holdouts = try XCTUnwrap(game.market?.holdouts)
        XCTAssertFalse(holdouts.players.isEmpty)
        let feed = game.leagueFeed.filter { $0.kind == .holdout }
        XCTAssertEqual(feed.count, min(30, holdouts.players.count))
        XCTAssertEqual(Set(feed.compactMap(\.playerID)).count, feed.count)
        for headline in feed {
            let player = try XCTUnwrap(headline.playerID)
            let club = try XCTUnwrap(headline.clubID)
            XCTAssertEqual(holdouts.players[player]?.club, club)
            XCTAssertEqual(headline.year, game.year + 1)
            XCTAssertEqual(headline.phase, .camp)
            XCTAssertTrue(game.isHoldingOut(player))
            let roster = try XCTUnwrap(game.clubs.first { $0.id == club })
            let rosterPlayer = try XCTUnwrap(roster.players.first { $0.id == player })
            XCTAssertTrue(headline.summary.contains(rosterPlayer.name))
            XCTAssertTrue(headline.summary.contains(roster.name))
        }

        let saved = try PropertyListEncoder().encode(game)
        var reopened = try PropertyListDecoder().decode(Career.self, from: saved)
        XCTAssertEqual(reopened.leagueFeed.filter { $0.kind == .holdout }, feed)

        let existing = reopened.market?.transactionSeasons?[holdouts.year]?.count ?? 0
        reopened.reportHoldoutsForOpener()
        let wire = try XCTUnwrap(reopened.market?.transactionSeasons?[holdouts.year])
        let reported = wire.dropFirst(existing)
        XCTAssertEqual(reported.count, holdouts.players.count)
        for entry in reported {
            let player = try XCTUnwrap(entry.playerIDs?.first)
            XCTAssertEqual(entry.headline, .holdout)
            XCTAssertEqual(entry.clubIDs?.first, holdouts.players[player]?.club)
            XCTAssertEqual(entry.phase, .camp)
            XCTAssertEqual(reopened.market?.holdouts?.players[player]?.ended, .reported)
        }
    }

    func testDatedFeedUsesNotableTransactionsAndPreservesTheirSubjects() throws {
        var game = Career(seed: 833)
        var market = try XCTUnwrap(game.market)
        let player = try XCTUnwrap(game.clubs[1].players.first)
        market.phase = .season
        market.newsYear = game.year
        market.newsWeek = 2
        market.appendNews("\(player.name) reported to camp.", clubs: [1], players: [player.id])
        market.appendNews("\(player.name) signed a contract.", clubs: [1], players: [player.id], headline: .contract)
        market.newsWeek = 3
        market.appendNews("\(player.name) continued his holdout.", clubs: [1], players: [player.id], headline: .holdout)
        game.market = market

        let feed = game.leagueFeed
        XCTAssertEqual(feed.map(\.kind), [.holdout, .contract])
        XCTAssertEqual(feed.map(\.week), [3, 2])
        XCTAssertEqual(feed.map(\.playerID), [player.id, player.id])
        XCTAssertEqual(feed.map(\.clubID), [1, 1])
    }

    func testClosedSeasonsFileMilestoneAndTrueRecordBreakOnce() throws {
        var game = Career(seed: 834)
        game.year = 2029
        let player = 90_001
        let seasons = [2025: 6_000, 2026: 6_100, 2027: 6_200, 2028: 6_800]
        game.history = seasons.keys.sorted().map { season in
            SeasonFinish(year: season, champion: 0, runnerUp: 16, standings: Standings.table(game.schedule))
        }
        game.playerHistory = [player: seasons.map { season, yards in
            var line = PlayerLine()
            line.passYards = yards
            return PlayerSeason(year: season, club: 0, line: line, name: "Robin Hart", position: .qb)
        }]

        let records = game.leagueFeed.filter { $0.kind == .record }
        let milestones = game.leagueFeed.filter { $0.kind == .milestone }
        XCTAssertEqual(records.map(\.year), [2028])
        XCTAssertEqual(milestones.map(\.year), [2028])
        let headline = try XCTUnwrap(records.first)
        XCTAssertEqual(headline.playerID, player)
        XCTAssertTrue(headline.summary.contains("6800"))
    }

    func testMidseasonFiringFilesOneDatedHeadlineAndLeadsToTheServingInterim() throws {
        var game = Career(seed: 918)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        while game.week < 7 { try game.advanceWeek() }

        let rival = (user + 5) % game.clubs.count
        let played = game.schedule.indices.filter { game.schedule[$0].played && game.schedule[$0].includes(rival) }
        let tie = try XCTUnwrap(played.first)
        for index in played {
            let home = game.schedule[index].home == rival
            game.schedule[index].homeScore = index == tie ? 17 : (home ? 3 : 24)
            game.schedule[index].awayScore = index == tie ? 17 : (home ? 24 : 3)
        }
        game.staffOffice?.pressure[rival] = max(1, game.offices[rival].patience - 1)
        XCTAssertTrue(game.rivalDismissesHeadCoachInSeason(rival))
        let former = try XCTUnwrap(game.staffMember(.head, club: rival))
        let start = Standings.table(game.schedule)[rival]
        XCTAssertEqual(start.ties, 1)
        let firingWeek = game.week
        try game.advanceWeek()

        let interim = try XCTUnwrap(game.staffMember(.head, club: rival))
        XCTAssertNotEqual(interim.id, former.id)
        func headlines(in career: Career) -> [LeagueHeadline] {
            career.leagueFeed.filter { $0.kind == .coachingChange && $0.clubID == rival }
        }
        let headline = try XCTUnwrap(headlines(in: game).first)
        XCTAssertEqual(headline.year, game.year)
        XCTAssertEqual(headline.phase, .season)
        XCTAssertEqual(headline.week, firingWeek)
        XCTAssertEqual(headline.period, "\(game.year) · Week \(firingWeek)")
        XCTAssertNil(headline.playerID)
        XCTAssertTrue(headline.summary.contains(game.clubs[rival].name))
        XCTAssertTrue(headline.summary.contains(former.name))
        XCTAssertTrue(headline.summary.contains(interim.name))
        XCTAssertTrue(headline.summary.contains("after a \(start.label) start."))

        let data = try PropertyListEncoder().encode(game)
        var reopened = try PropertyListDecoder().decode(Career.self, from: data)
        try reopened.advanceWeek()
        XCTAssertEqual(headlines(in: reopened), [headline])
        let office = try XCTUnwrap(reopened.clubReport(rival).first { $0.title == "Front office" })
        XCTAssertTrue(office.lines.contains { $0.hasPrefix("\(interim.name) · Interim head coach · ") })
    }

    func testLegacyTransactionDefaultsToAnOrdinaryWireEntry() throws {
        let record = Data(#"{"phase":"Season","week":3,"summary":"A transaction from an older save."}"#.utf8)
        let entry = try JSONDecoder().decode(LeagueTransaction.self, from: record)
        XCTAssertNil(entry.headline)
        XCTAssertEqual(entry.week, 3)
    }
}
