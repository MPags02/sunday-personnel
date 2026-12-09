import XCTest
@testable import PersonnelCore

/// The GM can see how many other clubs have an offer in for a free agent. The count is a read: it never changes
/// the round it describes.
final class RivalOfferCountTests: XCTestCase {
    private func spring(_ seed: UInt64) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .retention
        try game.openFreeAgency()
        return (game, club)
    }

    func testTheCountReadsTheOpeningOffersWithoutChangingTheRound() throws {
        let (game, club) = try spring(52_117)
        let counts = game.rivalOfferCounts()
        let agents = Set(try XCTUnwrap(game.market).freeAgents.map(\.id))
        XCTAssertFalse(counts.isEmpty, "rivals bid in the opening round")
        XCTAssertTrue(counts.keys.allSatisfy(agents.contains), "only free agents hold offers")
        XCTAssertTrue(counts.values.allSatisfy { (1..<game.clubs.count).contains($0) })
        XCTAssertEqual(game.rivalOfferCounts(), counts, "asking twice gives the same count")

        // The round resolves the same whether or not the GM looked first.
        var looked = game, unseen = game
        _ = looked.rivalOfferCounts()
        try looked.resolveMarketRound()
        try unseen.resolveMarketRound()
        XCTAssertEqual(looked.market?.signings, unseen.market?.signings)
        XCTAssertEqual(looked.random, unseen.random)

        // With no offer from the GM, the count is the figure each signing reports once the round is played.
        let signings = try XCTUnwrap(looked.market?.lastBiddingRound).entries.compactMap { entry in
            entry.signing.map { (id: entry.id, report: $0) }
        }
        XCTAssertGreaterThan(signings.count, 20)
        XCTAssertTrue(signings.contains { $0.report.reportedBidderCount > 1 })
        for signing in signings {
            XCTAssertNotEqual(signing.report.club, club)
            XCTAssertEqual(counts[signing.id], signing.report.reportedBidderCount)
        }
        // Nobody the count leaves out signed, and a counted player who did not sign is still a free agent.
        let signed = Set(signings.map(\.id))
        let waiting = Set(try XCTUnwrap(looked.market).freeAgents.map(\.id))
        XCTAssertTrue(counts.keys.allSatisfy { signed.contains($0) || waiting.contains($0) })
    }

    func testTheGMsOwnOfferIsNotCountedAndDoesNotMoveTheCount() throws {
        var (game, club) = try spring(52_117)
        let before = game.rivalOfferCounts()
        let market = try XCTUnwrap(game.market)
        let room = market.capRoom(for: game.clubs[club])
        // Any free agent rivals opened on whose valuation fits the GM's room.
        let target = try XCTUnwrap(market.freeAgents.first { player in
            before[player.id] != nil && game.clubs[club].players.count < 90
                && game.evaluation(of: player, for: club).estimate * 2 < room
        })
        let annual = game.evaluation(of: target, for: club).estimate
        try game.makeOffer(to: target.id, deal: try Deal(annual: annual, years: 1, guaranteed: 0, shape: .even))
        XCTAssertEqual(game.rivalOfferCounts(), before, "the GM's offer is not another club's")
    }

    func testCancellationStopsThePreviewAndLeavesGenuineSettlementAlone() async throws {
        let (game, user) = try spring(52_117)
        var expected = game
        try expected.resolveMarketRound()

        let (counts, cancelledPlan, settled) = try await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            let counts = game.rivalOfferCounts()
            var copy = game
            let ledger = try XCTUnwrap(copy.market)
            let priority = LeagueMarket.neutralListing(ledger.freeAgents)
            var cancelledPlan = false
            do {
                try RivalOfferForecast.$isCancellable.withValue(true) {
                    _ = try copy.rivalMarketPlan(in: ledger, priority: priority, user: user, limit: 90)
                }
            } catch is CancellationError {
                cancelledPlan = true
            }
            XCTAssertEqual(copy.random, game.random)

            try copy.resolveMarketRound()
            return (counts, cancelledPlan, copy)
        }.value

        XCTAssertTrue(counts.isEmpty)
        XCTAssertTrue(cancelledPlan)
        XCTAssertEqual(settled.market?.signings, expected.market?.signings)
        XCTAssertEqual(settled.random, expected.random)
    }

    func testThereIsNoCountOutsideSpringFreeAgency() throws {
        var game = Career(seed: 52_117)
        try game.acceptJob(game.openings[0])
        XCTAssertTrue(game.rivalOfferCounts().isEmpty)
    }
}
