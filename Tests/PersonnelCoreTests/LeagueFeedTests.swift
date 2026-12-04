import XCTest
@testable import PersonnelCore

final class LeagueFeedTests: XCTestCase {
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

    func testNotableUnsignedRetirementPreservesItsDateAndPlayerFile() throws {
        var game = Career(seed: 6184)
        try game.acceptJob(game.openings[0])
        game.staffOffice?.secureJob = true
        for _ in 1...22 { try game.advanceWeek() }

        var market = try XCTUnwrap(game.market)
        let index = try XCTUnwrap(market.freeAgents.firstIndex { game.statistics[$0.id] == nil })
        var veteran = market.freeAgents[index]
        veteran.age = 28
        veteran.skills = Skills(power: 85, speed: 85, technique: 85, awareness: 85, hands: 85, stamina: 85)
        market.freeAgents[index] = veteran
        game.market = market
        let lastClub = game.clubs[1].id
        let retirementYear = game.year + 1
        var line = PlayerLine()
        line.snaps = 300
        var history = game.playerHistory ?? [:]
        history[veteran.id] = ((game.year - 9)...(game.year - 2)).map {
            PlayerSeason(year: $0, club: lastClub, line: line, name: veteran.name, position: veteran.position)
        }
        game.playerHistory = history

        // Retention adds a year of age. At this age and standing only the idle rule can retire him.
        veteran.age += 1
        XCTAssertEqual(DevelopmentWork.retirementChance(veteran, shareAway: 1,
                                                         standing: game.overallRead(of: veteran, by: nil)), 0)
        try game.openRetention()
        let retired = try XCTUnwrap(game.retirees?.first { $0.id == veteran.id })
        XCTAssertEqual(retired.clubID, lastClub)
        let retirements = game.leagueFeed.filter { $0.kind == .retirement && $0.playerID == veteran.id }
        XCTAssertEqual(retirements.count, 1)
        let headline = try XCTUnwrap(retirements.first)
        XCTAssertEqual(headline.clubID, lastClub)
        XCTAssertEqual(headline.year, retirementYear)
        XCTAssertEqual(headline.phase, .retention)
        XCTAssertTrue(headline.summary.contains(veteran.name))
        XCTAssertTrue(headline.summary.contains("8 recorded seasons"))

        let restored = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(restored.leagueFeed.first { $0.id == headline.id }, headline)
        XCTAssertEqual(restored.retirees?.first { $0.id == veteran.id }, retired)
    }

    func testLegacyTransactionDefaultsToAnOrdinaryWireEntry() throws {
        let record = Data(#"{"phase":"Season","week":3,"summary":"A transaction from an older save."}"#.utf8)
        let entry = try JSONDecoder().decode(LeagueTransaction.self, from: record)
        XCTAssertNil(entry.headline)
        XCTAssertEqual(entry.week, 3)
    }
}
