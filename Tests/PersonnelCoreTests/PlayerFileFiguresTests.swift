import XCTest
@testable import PersonnelCore

final class PlayerFileFiguresTests: XCTestCase {
    func testGameChartFollowsAReceiversFiledGamesWeekByWeek() throws {
        var career = Career(seed: 39457)
        let receiver = career.clubs[0].depth(at: .wr)[0]
        let tackle = career.clubs[0].depth(at: .ot)[0]
        let idle = career.clubs[0].depth(at: .wr)[1]
        func stats(week: Int, fixture: Int, home: Bool, targets: Int, catches: Int, yards: Int, scores: Int,
                   homePoints: Int, awayPoints: Int) throws -> LeagueGameStats {
            var line = PlayerLine()
            line.snaps = 30
            line.targets = targets
            line.catches = catches
            line.receivingYards = yards
            line.receivingTD = scores
            var blocker = PlayerLine()
            blocker.snaps = 30
            var game = GameRecord(homeID: home ? 0 : 1, awayID: home ? 1 : 0)
            game.homePoints = homePoints
            game.awayPoints = awayPoints
            game.players[receiver.id] = line
            game.players[tackle.id] = blocker
            let fixture = Fixture(id: fixture, week: week, home: game.homeID, away: game.awayID)
            return try XCTUnwrap(LeagueGameStats(game, year: career.year, fixture: fixture,
                                                 homeRoster: home ? [receiver.id, tackle.id] : []))
        }
        career.leagueGameStats = [
            try stats(week: 3, fixture: 40, home: false, targets: 4, catches: 0, yards: 0, scores: 0, homePoints: 20, awayPoints: 13),
            try stats(week: 1, fixture: 2, home: true, targets: 9, catches: 6, yards: 88, scores: 1, homePoints: 24, awayPoints: 17),
        ]
        let chart = try XCTUnwrap(career.gameChart(for: receiver, season: career.year))
        XCTAssertEqual(chart.measure, "Receiving yards")
        XCTAssertEqual(chart.games.map(\.week), [1, 3])
        XCTAssertEqual(chart.games.map(\.value), [88, 0])
        XCTAssertEqual(chart.games[0].cells, ["9", "6", "88", "1"])
        XCTAssertEqual(chart.games.map(\.result), ["W 24-17", "L 13-20"])
        XCTAssertEqual(chart.games.map(\.home), [true, false])
        XCTAssertEqual(chart.games.map(\.opponent), [1, 1])
        XCTAssertEqual(chart.labels.count, chart.games[0].cells.count)
        XCTAssertNil(career.gameChart(for: tackle, season: career.year), "A lineman has no counting statistic to chart.")
        XCTAssertNil(career.gameChart(for: idle, season: career.year))
        XCTAssertNil(career.gameChart(for: receiver, season: career.year - 1))
    }

    func testSeasonStatRankCountsThePlayersAheadAndSkipsRates() {
        var career = Career(seed: 39457)
        let receivers = Array(career.clubs[0].depth(at: .wr).prefix(3))
        career.statistics = [:]
        for (index, player) in receivers.enumerated() {
            var line = PlayerLine()
            line.snaps = 100
            line.targets = 50
            line.catches = 30 - index
            line.receivingYards = [900, 700, 700][index]
            career.statistics[player.id] = line
        }
        XCTAssertEqual(career.seasonStatRank(of: receivers[0].id, in: .receivingYards, year: career.year), 1)
        XCTAssertEqual(career.seasonStatRank(of: receivers[1].id, in: .receivingYards, year: career.year), 2)
        XCTAssertEqual(career.seasonStatRank(of: receivers[2].id, in: .receivingYards, year: career.year), 2, "A tie shares the rank.")
        XCTAssertEqual(career.seasonStatRank(of: receivers[2].id, in: .receptions, year: career.year), 3)
        XCTAssertNil(career.seasonStatRank(of: receivers[0].id, in: .yardsPerReception, year: career.year))
        XCTAssertNil(career.seasonStatRank(of: receivers[0].id, in: .receivingTouchdowns, year: career.year), "A zero has no rank.")
        XCTAssertNil(career.seasonStatRank(of: receivers[0].id, in: .receivingYards, year: career.year - 3))
    }

    func testDevelopmentDriversNameTheSameInputsAsTheOutlook() throws {
        let career = Career(seed: 39457)
        let club = career.clubs[0]
        for player in club.players {
            let rows = career.developmentDrivers(of: player, observer: 0)
            let outlook = try XCTUnwrap(career.developmentOutlook(of: player, observer: 0))
            XCTAssertEqual(rows.first?.label, "Playing time")
            XCTAssertTrue(rows.contains { $0.label == "Age" && $0.fact.hasPrefix(String(player.age)) })
            XCTAssertEqual(Set(rows.map(\.id)).count, rows.count)
            XCTAssertEqual(rows.contains { $0.label == "Mentor" && $0.effect == .helps }, outlook.reason.contains("mentor "))
            if outlook.reason.contains("starting snaps") { XCTAssertEqual(rows[0].fact, "Starting snaps") }
            if outlook.reason.contains("few snaps") { XCTAssertEqual(rows[0].effect, .hurts) }
            if outlook.pace == .declining { XCTAssertTrue(rows.contains { $0.label == "Age" && $0.effect == .hurts }) }
        }
        let starter = try XCTUnwrap(club.depth(at: .qb).first)
        XCTAssertEqual(career.developmentDrivers(of: starter, observer: 0).first?.fact, "Starting snaps")
        let rival = career.clubs[1].players[0]
        XCTAssertFalse(career.developmentDrivers(of: rival, observer: 0).isEmpty)
    }
}
