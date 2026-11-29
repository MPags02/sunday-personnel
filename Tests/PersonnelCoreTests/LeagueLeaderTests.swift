import XCTest
@testable import PersonnelCore

final class LeagueLeaderTests: XCTestCase {
    func testTransferredPlayerAndTiedLeaderKeepTheirTotalsAfterRollover() {
        var game = Career(seed: 31)
        let first = game.clubs[0].depth(at: .qb)[0]
        let second = game.clubs[1].depth(at: .qb)[0]
        var early = PlayerLine(), late = PlayerLine(), total = PlayerLine()
        early.passYards = 120
        late.passYards = 80
        total.passYards = 200
        game.playerHistory = [first.id: [PlayerSeason(year: 2025, club: 0, line: early)]]
        game.statistics = [first.id: total, second.id: total]
        game.teamStatistics = [0: [first.id: early], 1: [first.id: late, second.id: total]]

        let season = game.leagueLeaders(in: 2026, for: .passing)
        XCTAssertEqual(season.map(\.rank), [1, 1])
        XCTAssertEqual(season.map(\.id), [first.id, second.id].sorted())
        let before = game.leagueLeaders(in: nil, for: .passing)
        XCTAssertEqual(before.map(\.total), [320, 200])
        XCTAssertEqual(before[0].contributions.map(\.total), [120, 80, 120])
        XCTAssertEqual(before[0].contributions.map(\.club), [0, 1, 0])

        game.archiveStatistics()
        let archived = game.leagueLeaders(in: nil, for: .passing)
        XCTAssertEqual(archived.map(\.total), before.map(\.total))
        XCTAssertEqual(archived[0].contributions.map(\.year), [2026, 2026, 2025])
        game.year = 2027
        game.statistics = [:]
        game.teamStatistics = [:]
        XCTAssertTrue(game.leagueLeaders(in: 2027, for: .passing).isEmpty)
        XCTAssertEqual(game.leagueLeaders(in: 2026, for: .passing).map(\.total), [200, 200])
        XCTAssertEqual(game.leagueLeaders(in: nil, for: .passing)[0].name, first.name)
    }
}
