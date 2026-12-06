import XCTest
@testable import PersonnelCore

/// The trade finder (#464) only reads: every answer it gives must be one the club's own decision confirms.
final class TradeFinderTests: XCTestCase {
    private func career(_ seed: UInt64 = 4_641, phase: LeaguePhase = .freeAgency, week: Int = 23) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.market?.phase = phase
        game.week = week
        return (game, user)
    }

    private func signed(_ game: Career, _ club: Int) -> [Athlete] {
        game.clubs[club].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }
    }

    func testEveryOfferForAShoppedPlayerIsOneTheClubSigns() throws {
        let (game, user) = try career()
        let before = game
        var offers = 0, completed = 0, withPlayers = 0
        let roster = signed(game, user)
        for index in stride(from: 0, to: roster.count, by: 6) {
            let assets = TradeAssets(players: [roster[index].id])
            for position in [nil, Position.cb, roster[index].position] as [Position?] {
                let replies = game.tradeOffers(for: assets, wanting: position)
                XCTAssertEqual(replies.offers.count + replies.passes.count, 31)
                XCTAssertEqual(replies.offers.map(\.returnValue), replies.offers.map(\.returnValue).sorted(by: >))
                XCTAssertTrue(replies.passes.allSatisfy { !$0.reason.isEmpty })
                for offer in replies.offers {
                    offers += 1
                    XCTAssertEqual(offer.proposal.buyer, user)
                    XCTAssertEqual(offer.proposal.offered, assets)
                    XCTAssertFalse(offer.proposal.wanted.empty)
                    XCTAssertTrue(try game.assess(offer.proposal).acceptable)
                    if let position {
                        let arrivals = game.clubs[offer.club].players.filter { offer.proposal.wanted.players.contains($0.id) }
                        XCTAssertTrue(arrivals.contains { $0.position == position })
                        withPlayers += 1
                    }
                    if offers % 9 == 0 {
                        var copy = game
                        try copy.submitTrade(offer.proposal)
                        XCTAssertTrue(copy.clubs[offer.club].players.contains { $0.id == roster[index].id })
                        completed += 1
                    }
                }
            }
        }
        XCTAssertEqual(game, before, "Reading offers changed the career or drew a random number.")
        XCTAssertGreaterThan(offers, 40)
        XCTAssertGreaterThan(completed, 3)
        XCTAssertGreaterThan(withPlayers, 0)
    }

    func testPicksCanBeShoppedToo() throws {
        let (game, user) = try career()
        let pick = try XCTUnwrap(game.availablePicks(user).first { $0.round == 2 })
        let replies = game.tradeOffers(for: TradeAssets(picks: [pick.id]), wanting: .wr)
        XCTAssertFalse(replies.offers.isEmpty)
        for offer in replies.offers { XCTAssertTrue(try game.assess(offer.proposal).acceptable) }
    }

    func testAskingPriceIsThePriceTheClubDecidesBy() throws {
        let (game, user) = try career()
        let before = game
        let cheapest = try XCTUnwrap(game.availablePicks(user).min { game.expectedPickValue($0) < game.expectedPickValue($1) })
        var compared = 0
        for position in [Position.qb, .wr, .cb, .k] {
            let targets = game.tradeTargets(at: position)
            XCTAssertFalse(targets.contains { $0.club == user })
            XCTAssertEqual(Set(targets.map(\.id)).count, targets.count)
            for target in targets where target.id % 4 == 0 {
                let trade = TradeProposal(id: 0, buyer: user, seller: target.club, offered: TradeAssets(picks: [cheapest.id]),
                                          wanted: TradeAssets(players: [target.id]), year: game.year, week: game.week)
                let quote = try XCTUnwrap(game.tradeQuote(trade))
                XCTAssertLessThanOrEqual(abs(quote.price.asking - target.asking), 2, "\(position) asking price")
                if quote.blocker == nil { XCTAssertEqual(quote.price, game.tradePrice(trade)) } else { XCTAssertNil(game.tradePrice(trade)) }
                XCTAssertEqual(target.capHit, game.market?.contracts[target.id]?.current)
                XCTAssertEqual(target.listed, game.saleAskingShare(trade) < 1)
                compared += 1
            }
        }
        XCTAssertEqual(game, before)
        XCTAssertGreaterThan(compared, 20)
    }

    func testWhatWouldItTakeNamesAPackageTheClubSigns() throws {
        let (game, user) = try career()
        let before = game
        var added = 0, sweetened = 0, refused = 0
        for position in [Position.wr, .cb, .edge, .ot] {
            for target in game.tradeTargets(at: position) where target.id % 3 == 0 {
                let open = TradeProposal(id: 0, buyer: user, seller: target.club, offered: TradeAssets(),
                                         wanted: TradeAssets(players: [target.id]), year: game.year, week: game.week)
                let answer = game.tradeCounter(to: open)
                switch answer.kind {
                case .add:
                    let deal = try XCTUnwrap(answer.proposal)
                    XCTAssertEqual(deal.wanted, open.wanted)
                    XCTAssertLessThanOrEqual(deal.offered.picks.count, 3)
                    XCTAssertTrue(try game.assess(deal).acceptable)
                    // When picks cannot close the gap the club names one player, with two picks at most (#467).
                    guard deal.offered.players.isEmpty else {
                        XCTAssertEqual(deal.offered.players.count, 1)
                        XCTAssertLessThanOrEqual(deal.offered.picks.count, 2)
                        continue
                    }
                    XCTAssertFalse(deal.offered.picks.isEmpty)
                    added += 1
                    // No single pick of the package can be left out.
                    if deal.offered.picks.count > 1 {
                        for drop in deal.offered.picks {
                            var thinner = deal
                            thinner.offered.picks.removeAll { $0 == drop }
                            XCTAssertFalse(try game.assess(thinner).acceptable)
                        }
                    }
                    // Overpaying with every pick makes the club add to its own side.
                    var rich = deal
                    rich.offered.picks = game.availablePicks(user).map(\.id)
                    let back = game.tradeCounter(to: rich)
                    if back.kind == .sweetened {
                        let richer = try XCTUnwrap(back.proposal)
                        XCTAssertEqual(richer.offered, rich.offered)
                        XCTAssertTrue(Set(richer.wanted.picks).isSuperset(of: rich.wanted.picks))
                        XCTAssertGreaterThan(richer.wanted.picks.count, rich.wanted.picks.count)
                        XCTAssertTrue(try game.assess(richer).acceptable)
                        sweetened += 1
                    }
                case .refused:
                    XCTAssertNil(answer.proposal)
                    XCTAssertFalse(answer.note.isEmpty)
                    refused += 1
                case .blocked:
                    XCTAssertFalse(try game.assess(try XCTUnwrap(answer.proposal)).feasible)
                case .accepted, .sweetened:
                    XCTFail("An empty offer cannot already be enough.")
                }
            }
        }
        XCTAssertEqual(game, before)
        XCTAssertGreaterThan(added, 10)
        XCTAssertGreaterThan(sweetened, 3)
        print("What would it take: \(added) packages, \(sweetened) sweetened, \(refused) refused")
    }

    func testAnOfferWithNothingAskedForGetsPicksBack() throws {
        let (game, user) = try career()
        let best = try XCTUnwrap(signed(game, user).max {
            (game.tradeValue(ofPlayer: $0.id, from: user, for: (user + 3) % 32) ?? 0) < (game.tradeValue(ofPlayer: $1.id, from: user, for: (user + 3) % 32) ?? 0)
        })
        let open = TradeProposal(id: 0, buyer: user, seller: (user + 3) % 32, offered: TradeAssets(players: [best.id]),
                                 wanted: TradeAssets(), year: game.year, week: game.week)
        let answer = game.tradeCounter(to: open)
        XCTAssertEqual(answer.kind, .sweetened)
        let deal = try XCTUnwrap(answer.proposal)
        XCTAssertEqual(deal.offered, open.offered)
        XCTAssertFalse(deal.wanted.picks.isEmpty)
        XCTAssertTrue(try game.assess(deal).acceptable)
    }

    func testAFullRosterGetsThePriceAndTheLimitInSeason() throws {
        let (game, user) = try career(phase: .season, week: 3)
        XCTAssertEqual(game.clubs[user].players.count, game.tradeRosterLimit)
        var blocked = 0
        for target in game.tradeTargets(at: .cb) where target.id % 5 == 0 {
            let open = TradeProposal(id: 0, buyer: user, seller: target.club, offered: TradeAssets(),
                                     wanted: TradeAssets(players: [target.id]), year: game.year, week: game.week)
            let answer = game.tradeCounter(to: open)
            guard answer.kind == .blocked else { continue }
            let deal = try XCTUnwrap(answer.proposal)
            XCTAssertTrue(answer.note.contains("roster spot"))
            XCTAssertFalse(try game.assess(deal).feasible)
            XCTAssertTrue(try game.assess(deal, ignoringLimits: true).acceptable)
            let quote = try XCTUnwrap(game.tradeQuote(deal))
            XCTAssertEqual(quote.price.shortfall, 0)
            XCTAssertNotNil(quote.blocker)
            // Sending a player back clears the limit, and the same question then gives a deal the club signs.
            var swap = open
            swap.offered.players = [try XCTUnwrap(game.clubs[user].depth(at: .cb).last).id]
            let second = game.tradeCounter(to: swap)
            if let fixed = second.proposal, second.kind != .blocked { XCTAssertTrue(try game.assess(fixed).acceptable) }
            blocked += 1
        }
        XCTAssertGreaterThan(blocked, 3)
        // Shopping a player for a player keeps both rosters at the limit.
        let corner = try XCTUnwrap(game.clubs[user].depth(at: .cb).first)
        let swaps = game.tradeOffers(for: TradeAssets(players: [corner.id]), wanting: .wr)
        XCTAssertFalse(swaps.offers.isEmpty)
        for offer in swaps.offers { XCTAssertTrue(try game.assess(offer.proposal).acceptable) }
    }

    func testBooksMatchTheLedgerAfterTheTrade() throws {
        let (game, user) = try career()
        let player = try XCTUnwrap(signed(game, user).max { (game.market?.contracts[$0.id]?.current ?? 0) < (game.market?.contracts[$1.id]?.current ?? 0) })
        let offer = try XCTUnwrap(game.tradeOffers(for: TradeAssets(players: [player.id])).offers.first)
        let books = game.tradeBooks(offer.proposal)
        XCTAssertEqual(books.map(\.club), [user, offer.club])
        var after = game
        try after.submitTrade(offer.proposal)
        let market = try XCTUnwrap(after.market)
        for side in books {
            XCTAssertEqual(side.roomBefore, game.market?.capRoom(for: game.clubs[side.club]))
            XCTAssertEqual(side.roomAfter, market.capRoom(for: after.clubs[side.club]))
            XCTAssertEqual(side.nextRoomAfter, market.capRoom(for: after.clubs[side.club], year: 1))
            XCTAssertEqual(side.rosterAfter, after.clubs[side.club].players.count)
            XCTAssertLessThanOrEqual(side.rosterAfter, side.rosterLimit)
        }
        XCTAssertGreaterThan(books[0].roomAfter, books[0].roomBefore)
    }

    func testPartnerLinesCoverEveryRivalByTheStaffRead() throws {
        let (game, user) = try career()
        let lines = game.tradePartnerLines()
        XCTAssertEqual(lines.map(\.club), game.clubs.indices.filter { $0 != user })
        for line in lines {
            let position = try XCTUnwrap(line.weakest)
            let club = game.clubs[line.club]
            let starters = club.depth(at: position).filter { $0.weeksOut == 0 }.prefix(position.startingJobs(in: club.plan))
            XCTAssertEqual(line.weakestRead, starters.map { game.staffGrade(of: $0, for: user) }.min())
            XCTAssertEqual(line.capRoom, game.market?.capRoom(for: club))
            XCTAssertEqual(line.picks, game.availablePicks(line.club).count)
        }
    }

    func testPickEquivalentFollowsThePickChart() throws {
        let (game, user) = try career()
        XCTAssertEqual(game.pickEquivalent(0), "–")
        for round in 1...7 {
            let pick = try XCTUnwrap(game.availablePicks(user).first { $0.round == round && $0.year == game.year + 1 } ?? game.availablePicks(user).first { $0.round == round })
            let label = game.pickEquivalent(Int(game.expectedPickValue(pick)))
            XCTAssertTrue(["R\(max(1, round - 1))", "R\(round)", "R\(min(7, round + 1))", "<R7"].contains(label) || label.hasSuffix("×R1"), "\(round) read as \(label)")
        }
    }
}
