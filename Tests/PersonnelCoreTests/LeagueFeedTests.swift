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
        game.market = nil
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

        let expected = game.leagueFeed
        let records = expected.filter { $0.kind == .record }
        let milestones = expected.filter { $0.kind == .milestone }
        XCTAssertEqual(records.map(\.year), [2028])
        XCTAssertEqual(milestones.map(\.year), [2028])
        let headline = try XCTUnwrap(records.first)
        XCTAssertEqual(headline.playerID, player)
        XCTAssertTrue(headline.summary.contains("6800"))

        let seasonsToFile = try XCTUnwrap(game.playerHistory?[player])
        game.historyArchive.active?[player] = nil
        game.historyArchive.filed[player] = try XCTUnwrap(FiledPlayerSeasons(seasonsToFile))
        var checks = 0
        XCTAssertThrowsError(try game.leagueFeed(checkingCancellation: {
            checks += 1
            // The request and its one recent completed season precede the first filed page.
            if checks == 3 { throw CancellationError() }
        })) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(checks, 3)

        var withoutHistory = game
        withoutHistory.playerHistory = nil
        var checksWithoutHistory = 0
        _ = withoutHistory.leagueFeed(checkingCancellation: { checksWithoutHistory += 1 })
        checks = 0
        XCTAssertEqual(game.leagueFeed(checkingCancellation: { checks += 1 }), expected)
        XCTAssertEqual(checks, checksWithoutHistory + 1)
    }

    func testNewsMatchesDecodedSeasonsWhenPlayerCareersAreFiled() throws {
        var game = Career(seed: 835)
        game.year = 2029
        game.market = nil
        let years = 2021...2028
        game.history = years.map {
            SeasonFinish(year: $0, champion: 0, runnerUp: 16, standings: Standings.table(game.schedule))
        }
        let retired = try XCTUnwrap(game.clubs[0].players.first)
        game.retirees = [RetiredPlayer(athlete: retired, clubID: 0, year: 2028)]
        let players = [retired.id, 90_002, 90_003, 90_004, 90_005]
        var histories: [Int: [PlayerSeason]] = [:]
        for (index, player) in players.enumerated() {
            histories[player] = years.reversed().map { year in
                let latest = year == years.upperBound
                var line = PlayerLine()
                line.snaps = 800
                switch index {
                case 0: line.passYards = latest ? 8_000 : 2_500
                case 1: line.rushYards = latest ? 900 : 600
                case 2: line.receivingYards = latest ? 900 : 600
                case 3: line.defensiveSacks = latest ? 8.5 : 6
                default: line.interceptionsMade = latest ? 4 : 3
                }
                return PlayerSeason(year: year, club: index, line: line, name: "Player \(index)", splits: [index: line])
            }
        }
        histories[retired.id]?.append(PlayerSeason(year: 2020, club: 0, line: PlayerLine()))
        game.playerHistory = histories

        let expected = game.leagueFeed
        XCTAssertEqual(Set(expected.filter { $0.kind == .record }.compactMap(\.playerID)), Set(players))
        XCTAssertEqual(Set(expected.filter { $0.kind == .milestone }.compactMap(\.playerID)), Set(players))
        let retirement = try XCTUnwrap(expected.first { $0.kind == .retirement })
        XCTAssertEqual(retirement.figure, "8")
        XCTAssertTrue(retirement.summary.contains(retired.name))

        for (player, history) in histories {
            game.historyArchive.active?[player] = nil
            game.historyArchive.filed[player] = try XCTUnwrap(FiledPlayerSeasons(history))
        }
        XCTAssertEqual(game.leagueFeed, expected)
    }

    func testLegacyTransactionDefaultsToAnOrdinaryWireEntry() throws {
        let record = Data(#"{"phase":"Season","week":3,"summary":"A transaction from an older save."}"#.utf8)
        let entry = try JSONDecoder().decode(LeagueTransaction.self, from: record)
        XCTAssertNil(entry.headline)
        XCTAssertEqual(entry.week, 3)
    }
}
