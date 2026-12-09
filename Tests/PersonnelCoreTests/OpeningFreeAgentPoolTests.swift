import XCTest
@testable import PersonnelCore

final class OpeningFreeAgentPoolTests: XCTestCase {
    func testANewLeagueOpensWithStreetPlayersInARostersShape() throws {
        var random = RandomSource(seed: 585)
        let clubs = Career(seed: 585).clubs
        let market = LeagueMarket(clubs: clubs, random: &random)
        let street = market.freeAgents.filter { $0.id >= 4_100 }
        let veterans = market.freeAgents.filter { $0.id < 4_100 }
        // The original pool is still there: five at every position and eight more kickers.
        XCTAssertEqual(veterans.count, 78)
        for position in Position.allCases {
            XCTAssertEqual(veterans.filter { $0.position == position }.count, position == .k ? 13 : 5)
            let added = street.filter { $0.position == position }.count
            XCTAssertEqual(added, position == .k ? 0 : LeagueMarket.openingStreetPlayers(at: position))
        }
        // More receivers than tight ends, and several of each: the pool follows the roster.
        XCTAssertGreaterThan(street.filter { $0.position == .wr }.count, street.filter { $0.position == .te }.count)
        XCTAssertGreaterThanOrEqual(street.filter { $0.position == .te }.count, 8)
        XCTAssertGreaterThanOrEqual(market.freeAgents.count, 240)
        // They run younger than the veterans and no stronger.
        func mean(_ values: [Int]) -> Double { Double(values.reduce(0, +)) / Double(values.count) }
        XCTAssertLessThan(mean(street.map(\.age)), mean(veterans.map(\.age)))
        XCTAssertLessThanOrEqual(mean(street.map(\.grade)), mean(veterans.map(\.grade)))
        XCTAssertTrue(street.allSatisfy { (22...33).contains($0.age) })
        // Nobody shares an id or a name with anyone already in the league.
        let everyone = clubs.flatMap(\.players) + market.freeAgents
        XCTAssertEqual(Set(everyone.map(\.id)).count, everyone.count)
        XCTAssertEqual(Set(market.freeAgents.map(\.name)).count, market.freeAgents.count)
        XCTAssertTrue(Set(market.freeAgents.map(\.name)).isDisjoint(with: clubs.flatMap { $0.players.map(\.name) }))
    }

    func testTheStreetPlayersLeaveTheSharedStreamWhereItWas() throws {
        let clubs = Career(seed: 586).clubs
        var first = RandomSource(seed: 586), second = RandomSource(seed: 586)
        let market = LeagueMarket(clubs: clubs, random: &first)
        let again = LeagueMarket(clubs: clubs, random: &second)
        XCTAssertEqual(market.freeAgents, again.freeAgents)
        XCTAssertEqual(first, second)
        // The shared stream is drawn only for contracts and the original seventy: replaying those draws by hand
        // lands on the same state, so the extra kickers and the street players took nothing from it.
        var replay = RandomSource(seed: 586)
        for club in clubs {
            for _ in club.players { _ = replay.unit() }
            _ = replay.unit()
            for _ in club.players { _ = replay.integer(1...4) }
        }
        var names = Set(clubs.flatMap { $0.players.map(\.name) })
        for index in 0..<70 {
            let age = replay.integer(22...34)
            let level = Double(replay.integer(47...75))
            _ = RosterFactory.athlete(id: 4_000 + index, position: Position.allCases[index % Position.allCases.count], age: age,
                                      level: level, random: &replay, usedNames: &names)
        }
        XCTAssertEqual(first, replay)
    }
}
