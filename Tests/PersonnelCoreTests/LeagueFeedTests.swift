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

    func testSavedMidseasonDismissalShowsItsWeekRecordAndServingInterim() throws {
        var season = Career(seed: 81_132)
        let user = try XCTUnwrap(season.openings.first)
        try season.acceptJob(user)
        let rival = (user + 1) % season.clubs.count
        season.week = 10
        let played = season.schedule.indices.filter { season.schedule[$0].week <= season.week }
        var tied = false
        for index in played {
            let fixture = season.schedule[index]
            if fixture.includes(rival) && !tied {
                season.schedule[index].homeScore = 17
                season.schedule[index].awayScore = 17
                tied = true
            } else {
                let homeWins = fixture.home != rival
                season.schedule[index].homeScore = homeWins ? 24 : 10
                season.schedule[index].awayScore = homeWins ? 10 : 24
            }
        }
        season.staffOffice?.pressure[rival] = season.offices[rival].patience

        var dismissed: Career?
        for seed in UInt64(0)..<200 {
            var trial = season
            trial.developmentSeed = seed
            trial.reviewRivalHeadCoachesInSeason()
            if trial.staffOffice?.inSeasonDismissals?.contains(where: { $0.club == rival }) == true {
                dismissed = trial
                break
            }
        }
        var game = try XCTUnwrap(dismissed)
        let firing = try XCTUnwrap(game.staffOffice?.inSeasonDismissals?.first { $0.club == rival })
        XCTAssertEqual(firing.ties, 1)
        let headlines = game.leagueFeed.filter { $0.kind == .coachingChange && $0.clubID == rival }
        let row = try XCTUnwrap(headlines.first)
        XCTAssertEqual(headlines.count, 1)
        XCTAssertEqual(row.period, "\(game.year) · Week 10")
        XCTAssertEqual(row.phase, .season)
        XCTAssertNil(row.playerID)
        XCTAssertTrue(row.summary.contains(game.clubs[rival].name))
        XCTAssertTrue(row.summary.contains(firing.formerName))
        XCTAssertTrue(row.summary.contains(firing.interimName))
        XCTAssertTrue(row.summary.contains(firing.record))

        game.week += 1
        let save = try PropertyListEncoder().encode(game)
        var reopened = try PropertyListDecoder().decode(Career.self, from: save)
        reopened.reviewRivalHeadCoachesInSeason()
        XCTAssertEqual(reopened.leagueFeed.filter { $0.kind == .coachingChange && $0.clubID == rival }, [row])
        let office = try XCTUnwrap(reopened.clubReport(rival).first { $0.title == "Front office" })
        XCTAssertTrue(office.lines.contains { $0.hasPrefix("\(firing.interimName) · Interim head coach · ") })
    }

    func testLegacyTransactionDefaultsToAnOrdinaryWireEntry() throws {
        let record = Data(#"{"phase":"Season","week":3,"summary":"A transaction from an older save."}"#.utf8)
        let entry = try JSONDecoder().decode(LeagueTransaction.self, from: record)
        XCTAssertNil(entry.headline)
        XCTAssertEqual(entry.week, 3)
    }
}
