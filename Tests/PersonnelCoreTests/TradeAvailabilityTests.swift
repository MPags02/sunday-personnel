import XCTest
@testable import PersonnelCore

/// Rivals say who is available (#467): a status the GM can read, and the same answer from the club's decision.
final class TradeAvailabilityTests: XCTestCase {
    private func career(_ seed: UInt64 = 4_641, phase: LeaguePhase = .freeAgency, week: Int = 23) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.market?.phase = phase
        game.week = week
        return (game, user)
    }

    private func everyTarget(_ game: Career) -> [TradeTarget] {
        Position.allCases.flatMap { game.tradeTargets(at: $0) }
    }

    func testAFranchiseQuarterbackHasAPriceAndItIsSteep() throws {
        let (game, user) = try career()
        let before = game
        let kept = everyTarget(game).filter { $0.availability == .franchise }
        XCTAssertFalse(kept.isEmpty)
        let cheapest = try XCTUnwrap(game.availablePicks(user).min { game.expectedPickValue($0) < game.expectedPickValue($1) })
        for target in kept {
            XCTAssertEqual(target.player.position, .qb)
            XCTAssertGreaterThanOrEqual(target.player.grade, 80)
            XCTAssertEqual(game.clubs[target.club].depth(at: .qb).first?.id, target.id)
            XCTAssertFalse(target.listed)
            // Every player has a price: his is three times what his club thinks he is worth, plus its margin.
            let own = try XCTUnwrap(game.tradeValue(ofPlayer: target.id, from: target.club, for: target.club))
            let small = TradeProposal(id: 0, buyer: user, seller: target.club, offered: TradeAssets(picks: [cheapest.id]),
                                      wanted: TradeAssets(players: [target.id]), year: game.year, week: game.week)
            let quote = try XCTUnwrap(game.tradeQuote(small))
            XCTAssertLessThanOrEqual(abs(quote.price.asking - target.asking), 2)
            if own > 0 {
                XCTAssertLessThanOrEqual(abs(quote.price.premium - own * 2), 2)
                XCTAssertGreaterThanOrEqual(target.asking, own * 3)
            }
            XCTAssertFalse(try game.assess(small, ignoringLimits: true).acceptable)
            // The club's answer follows the price alone, whatever the package.
            let everything = TradeAssets(players: game.clubs[user].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }
                                            .sorted { $0.grade > $1.grade }.prefix(6).map(\.id),
                                         picks: game.availablePicks(user).map(\.id))
            let rich = TradeProposal(id: 0, buyer: user, seller: target.club, offered: everything,
                                     wanted: TradeAssets(players: [target.id]), year: game.year, week: game.week)
            let price = try XCTUnwrap(game.tradeQuote(rich)).price
            XCTAssertEqual(try game.assess(rich, ignoringLimits: true).acceptable, price.shortfall == 0)
        }
        XCTAssertTrue(game.clubs[user].players.allSatisfy { game.tradeAvailability(of: $0.id, from: user) == .available })
        XCTAssertEqual(game, before)
    }

    func testACoreStarterCostsAPremiumThatThePriceShows() throws {
        let (game, user) = try career()
        let targets = everyTarget(game)
        let cheapest = try XCTUnwrap(game.availablePicks(user).min { game.expectedPickValue($0) < game.expectedPickValue($1) })
        var core = 0, plain = 0
        for target in targets where target.availability == .core || target.id % 7 == 0 {
            let offer = TradeProposal(id: 0, buyer: user, seller: target.club, offered: TradeAssets(picks: [cheapest.id]),
                                      wanted: TradeAssets(players: [target.id]), year: game.year, week: game.week)
            let quote = try XCTUnwrap(game.tradeQuote(offer))
            XCTAssertLessThanOrEqual(abs(quote.price.asking - target.asking), 2)
            let rowTotal = quote.price.rows.first { $0.label == "Asking price" }?.value
            XCTAssertEqual(rowTotal, quote.price.asking)
            switch target.availability {
            case .core:
                let own = try XCTUnwrap(game.tradeValue(ofPlayer: target.id, from: target.club, for: target.club))
                XCTAssertGreaterThanOrEqual(target.player.grade, 85)
                XCTAssertLessThanOrEqual(target.player.age, 30)
                XCTAssertGreaterThan(quote.price.premium, 0)
                XCTAssertGreaterThanOrEqual(quote.price.premium, own / 4 - 1)
                XCTAssertLessThanOrEqual(quote.price.premium, own + 1)
                XCTAssertTrue(quote.price.rows.contains { $0.label == "Core or franchise premium" })
                core += 1
            case .available, .forSale:
                XCTAssertEqual(quote.price.premium, 0)
                plain += 1
            case .franchise:
                XCTAssertGreaterThan(quote.price.premium, 0)
            }
        }
        XCTAssertGreaterThan(core, 10)
        XCTAssertGreaterThan(plain, 50)
        XCTAssertEqual(targets.filter { $0.availability == .forSale }.map(\.id), targets.filter(\.listed).map(\.id))
    }

    func testAskingForPicksGetsPicksEvenFromAFullRoster() throws {
        let (game, user) = try career(phase: .season, week: 3)
        let before = game
        XCTAssertTrue(game.clubs.contains { $0.id != user && $0.players.count == 53 })
        var waivers = 0, offers = 0
        let roster = game.clubs[user].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }
        for index in stride(from: 0, to: roster.count, by: 9) {
            let replies = game.tradeOffers(for: TradeAssets(players: [roster[index].id]))
            for offer in replies.offers {
                offers += 1
                XCTAssertTrue(offer.proposal.wanted.players.isEmpty, "Asked for picks, offered a player")
                XCTAssertFalse(offer.proposal.wanted.picks.isEmpty)
                let waived = try XCTUnwrap(game.tradeRoomReleases(offer.proposal))
                guard !waived.isEmpty, waivers < 4 else { continue }
                waivers += 1
                var after = game
                try after.submitTrade(offer.proposal)
                XCTAssertLessThanOrEqual(after.clubs[offer.club].players.count, 53)
                XCTAssertTrue(after.clubs[offer.club].players.contains { $0.id == roster[index].id })
                for player in waived {
                    XCTAssertFalse(after.clubs[offer.club].players.contains { $0.id == player.id })
                    XCTAssertLessThanOrEqual(game.market?.contracts[player.id]?.current ?? .max, 1_000)
                }
                let books = game.tradeBooks(offer.proposal)
                XCTAssertEqual(books[1].rosterAfter, after.clubs[offer.club].players.count)
                XCTAssertEqual(books[1].waived.map(\.id), waived.map(\.id))
            }
        }
        XCTAssertGreaterThan(offers, 20)
        XCTAssertGreaterThan(waivers, 0)
        XCTAssertEqual(game, before)
    }

    func testACounterNamesAPlayerWhenPicksCannotCloseTheGap() throws {
        var (game, user) = try career()
        // With no picks left, only a player can pay for a starter.
        for index in game.pickRights?.indices ?? 0..<0 where game.pickRights?[index].owner == user {
            game.pickRights?[index].owner = (user + 1) % 32
        }
        XCTAssertTrue(game.availablePicks(user).isEmpty)
        var named = 0
        for target in game.tradeTargets(at: .wr) where target.availability == .available && target.asking > 8_000 && target.id % 2 == 0 {
            let open = TradeProposal(id: 0, buyer: user, seller: target.club,
                                     offered: TradeAssets(players: [try XCTUnwrap(game.clubs[user].depth(at: .k).first).id]),
                                     wanted: TradeAssets(players: [target.id]), year: game.year, week: game.week)
            let answer = game.tradeCounter(to: open)
            guard answer.kind == .add, let deal = answer.proposal else { continue }
            XCTAssertEqual(deal.wanted, open.wanted)
            XCTAssertEqual(deal.offered.players.count, 2)
            XCTAssertTrue(deal.offered.picks.isEmpty)
            XCTAssertTrue(try game.assess(deal, ignoringLimits: true).acceptable)
            XCTAssertFalse(try game.assess(open, ignoringLimits: true).acceptable)
            named += 1
        }
        XCTAssertGreaterThan(named, 3)
    }

    func testPickTermsReadAsDraftPicks() throws {
        let (game, _) = try career()
        let first = Int(29_000 * Double(game.market?.cap ?? LeagueMarket.standardCap) / Double(LeagueMarket.standardCap))
        XCTAssertEqual(game.pickEquivalent(first), "R1")
        XCTAssertEqual(game.pickEquivalent(first * 2), "2×R1")
        XCTAssertEqual(game.pickEquivalent(first * 3 / 2), "1.5×R1")
        XCTAssertEqual(game.pickTerms(first * 2), "2 first-round picks")
        XCTAssertEqual(game.pickTerms(first), "a round 1 pick")
        XCTAssertEqual(game.pickTerms(1), "less than a round 7 pick")
        XCTAssertEqual(game.pickTerms(0), "nothing")
    }
}
