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

    func testLegacyTransactionDefaultsToAnOrdinaryWireEntry() throws {
        let record = Data(#"{"phase":"Season","week":3,"summary":"A transaction from an older save."}"#.utf8)
        let entry = try JSONDecoder().decode(LeagueTransaction.self, from: record)
        XCTAssertNil(entry.headline)
        XCTAssertEqual(entry.week, 3)
    }
}
