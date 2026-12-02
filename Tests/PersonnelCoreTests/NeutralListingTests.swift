import XCTest
@testable import PersonnelCore

/// Free-agent pools are listed in a stable order no club's read decides, never by true overalls.
final class NeutralListingTests: XCTestCase {
    private struct SearchSummary: Equatable {
        let club: Int, position: Position, candidates: [MarketOffer], openings: Int, preferences: [Double]
    }

    private func summary(_ plan: RivalMarketPlan) -> [SearchSummary] {
        plan.searches.map { SearchSummary(club: $0.club, position: $0.position, candidates: $0.candidates,
                                          openings: $0.openings, preferences: $0.preferences) }
    }

    func testListingIsByIdAndIgnoresTrueOveralls() throws {
        let game = Career(seed: 684)
        let pool = try XCTUnwrap(game.market?.freeAgents.prefix(40)).map { $0 }
        XCTAssertEqual(LeagueMarket.neutralListing(pool).map(\.id), pool.map(\.id).sorted())
        var reshaped = pool
        for i in reshaped.indices {
            let level = Double(40 + (i * 37) % 59)
            reshaped[i].skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
        }
        XCTAssertEqual(LeagueMarket.neutralListing(reshaped).map(\.id), LeagueMarket.neutralListing(pool).map(\.id))
    }

    func testRivalSpringPlanDoesNotDependOnTheOrderThePoolArrivesIn() throws {
        var game = Career(seed: 6026)
        let user = game.openings[0]
        try game.acceptJob(user)
        var ledger = try XCTUnwrap(game.market)
        ledger.phase = .freeAgency
        ledger.round = 1
        ledger.freeAgents = Array(ledger.freeAgents.prefix(60))
        game.market = ledger
        let pool = ledger.freeAgents
        var byId = game, reversed = game, byTruth = game
        let first = try byId.rivalMarketPlan(in: ledger, priority: pool.sorted { $0.id < $1.id }, user: user, limit: 90)
        let second = try reversed.rivalMarketPlan(in: ledger, priority: pool.sorted { $0.id > $1.id }, user: user, limit: 90)
        let third = try byTruth.rivalMarketPlan(in: ledger, priority: pool.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade },
                                                user: user, limit: 90)
        XCTAssertFalse(first.searches.isEmpty)
        XCTAssertEqual(summary(first), summary(second))
        XCTAssertEqual(summary(first), summary(third))
        XCTAssertEqual(byId.random.state, reversed.random.state)
        XCTAssertEqual(byId.random.state, byTruth.random.state)
    }

    func testCampCutsLeaveTheFreeAgentPoolInTheNeutralListing() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        game.market?.phase = .camp
        let rival = (user + 3) % game.clubs.count
        let before = try XCTUnwrap(game.market?.freeAgents)
        XCTAssertNotEqual(before.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }.map(\.id), before.map(\.id).sorted(),
                          "Ordering by true overall would give a different list.")
        try game.completeCampRoster(for: rival)
        let after = try XCTUnwrap(game.market?.freeAgents)
        XCTAssertEqual(after.map(\.id), after.map(\.id).sorted())
    }
}
