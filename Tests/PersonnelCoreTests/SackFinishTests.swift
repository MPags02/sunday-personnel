import XCTest
@testable import PersonnelCore

final class SackFinishTests: XCTestCase {
    func testTwoActiveRushersCanSecureTheTackleButLateContactEarnsNothing() throws {
        let teams = Career(seed: 33781).clubs
        let passer = teams[0].depth(at: .qb)[0]
        let edge = teams[1].depth(at: .edge)[0], tackle = teams[1].depth(at: .dt)[0]
        let first = SackFinish.Approach(player: edge, contact: 2.7)
        func finish(other: Athlete, at time: Double) throws -> SackFinish {
            try XCTUnwrap(SackFinish.resolve(quarterback: passer, rushers: [.init(player: other, contact: time), first], seed: 8))
        }
        let shared = try finish(other: tackle, at: 2.72)
        XCTAssertEqual(shared.firstID, edge.id)
        XCTAssertEqual(shared.sharedID, tackle.id)
        XCTAssertLessThan(try XCTUnwrap(shared.sharedContact), shared.securedAt)
        XCTAssertNil(try finish(other: tackle, at: shared.securedAt - 0.001).sharedID)
        XCTAssertNil(try finish(other: tackle, at: shared.securedAt + 0.3).sharedID)
        XCTAssertNil(try finish(other: edge, at: 2.71).sharedID)
        XCTAssertEqual(try finish(other: tackle, at: 2.25).firstID, tackle.id)
    }

    func testHistoricalIntegerGameAndFractionalGameSurviveASeasonAndCareerReopen() throws {
        var career = Career(seed: 48416)
        let player = career.clubs[0].depth(at: .dt)[0]
        var line = PlayerLine()
        line.snaps = 8
        let object = try PropertyListSerialization.propertyList(from: PropertyListEncoder().encode(line), format: nil)
        var old = try XCTUnwrap(object as? [String: Any])
        old["defensiveSacks"] = 2
        let data = try PropertyListSerialization.data(fromPropertyList: old, format: .binary, options: 0)
        let oldLine = try PropertyListDecoder().decode(PlayerLine.self, from: data)
        XCTAssertEqual(oldLine.defensiveSacks, 2)
        var prior = GameRecord(homeID: 0, awayID: 1), recent = prior
        prior.players[player.id] = oldLine
        line.defensiveSacks = 0.5
        recent.players[player.id] = line
        let fixtures = [Fixture(id: 0, week: 1, home: 0, away: 1), Fixture(id: 16, week: 2, home: 0, away: 1)]
        career.leagueGameStats = try zip([prior,recent], fixtures).map { game, fixture in
            try XCTUnwrap(LeagueGameStats(game, year: career.year, fixture: fixture, homeRoster: [player.id]))
        }
        var total = oldLine
        total.add(line)
        career.statistics = [player.id: total]
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        for scope in [reopened.year, nil] as [Int?] {
            let leader = try XCTUnwrap(reopened.leagueLeaders(in: scope, for: .sacks).first)
            XCTAssertEqual(leader.id, player.id)
            XCTAssertEqual(leader.total, 2.5)
            let weeks = reopened.leaderGames(for: player.id, season: scope, stat: .sacks)
            XCTAssertEqual(weeks.map(\.value), [0.5, 2])
            XCTAssertEqual(weeks.map { $0.valueLabel(for: .sacks) }, ["0.5","2"])
        }
    }
}
