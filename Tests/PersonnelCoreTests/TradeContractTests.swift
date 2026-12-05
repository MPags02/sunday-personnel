import XCTest
@testable import PersonnelCore

final class TradeContractTests: XCTestCase {
    func testRemainingSalaryAndReleaseRightsChangeThePriceOfControl() throws {
        let rental = try Deal(annual: 10_000, years: 1, guaranteed: 3_000, shape: .even)
        let cheap = try Deal(annual: 6_000, years: 4, guaranteed: 24_000, shape: .even)
        let locked = try Deal(annual: 35_000, years: 4, guaranteed: 140_000, shape: .even)
        let option = try Deal(annual: 35_000, years: 4, guaranteed: 0, shape: .even)
        func worth(_ agreement: Deal?) -> Double { rental.tradeSurplus(annualValue: 10_000, extension: agreement) }
        XCTAssertGreaterThan(worth(cheap), worth(nil))
        XCTAssertEqual(worth(option), worth(nil))
        XCTAssertLessThan(worth(locked), worth(option))
        var back = try Deal(annual: 10_000, years: 3, guaranteed: 0, shape: .back)
        var front = try Deal(annual: 10_000, years: 3, guaranteed: 0, shape: .front)
        back.payYear()
        front.payYear()
        XCTAssertEqual(back.originalAnnual, front.originalAnnual)
        XCTAssertLessThan(back.tradeSurplus(annualValue: 13_000, extension: nil), front.tradeSurplus(annualValue: 13_000, extension: nil))
    }

    func testContractLabelDistinguishesCurrentTermsFromASignedExtension() throws {
        var game = Career(seed: 19674)
        let club = game.openings[1]
        try game.acceptJob(club)
        let receiver = try XCTUnwrap(game.clubs[club].depth(at: .wr).first)
        game.market?.contracts[receiver.id] = try Deal(annual: 20_000, years: 1, guaranteed: 20_000, shape: .even)
        let current = "1 yr · $20.00M/yr"
        XCTAssertEqual(game.market?.contractLabel(for: receiver.id, currentTerms: current), current)
        let future = try Deal(annual: 14_500, years: 3, guaranteed: 31_000, shape: .back)
        game.market?.extensions[receiver.id] = future
        XCTAssertEqual(game.market?.contractLabel(for: receiver.id, currentTerms: current), current + "\n+ 3 yr extension")
        let restored = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertEqual(restored.market?.contractLabel(for: receiver.id, currentTerms: "$12.22M"), "$12.22M\n+ 3 yr extension")
        var ledger = try XCTUnwrap(restored.market)
        ledger.contracts[receiver.id] = ledger.extensions.removeValue(forKey: receiver.id)
        XCTAssertEqual(ledger.contractLabel(for: receiver.id, currentTerms: "3 yr · $14.50M/yr"), "3 yr · $14.50M/yr")
    }

    func testABuyerPricesAOneYearSpringSigningByItsContractSurplus() throws {
        var game = Career(seed: 114)
        let owner = game.openings[0], buyer = (owner + 1) % game.clubs.count
        try game.acceptJob(owner)
        game.market?.phase = .freeAgency
        game.week = 23
        let player = try XCTUnwrap(game.clubs[owner].depth(at: .qb).first)
        let deal = try Deal(annual: 1_000, years: 1, guaranteed: 200, shape: .even)
        game.market?.contracts[player.id] = deal
        let asset = TradeAssets(players: [player.id])
        let ordinary = try game.tradeValue(asset, from: owner, for: buyer)
        let ownerRead = try game.tradeValue(asset, from: owner, for: owner)

        game.market?.signings = [player.id: SigningReport(year: game.year, week: game.week, club: owner, bidders: 1,
                                                         terms: deal, reason: "The player accepted the offer.")]
        let expected = deal.tradeSurplus(annualValue: game.evaluation(of: player, for: buyer).estimate, extension: nil)
        XCTAssertEqual(try game.tradeValue(asset, from: owner, for: buyer), expected, accuracy: 1e-9)
        XCTAssertEqual(try game.tradeValue(asset, from: owner, for: owner), ownerRead, accuracy: 1e-9)
        XCTAssertLessThan(expected, ordinary)

        var extended = game
        extended.market?.extensions[player.id] = try Deal(annual: 4_000, years: 2, guaranteed: 4_000, shape: .even)
        let renewed = try extended.tradeValue(asset, from: owner, for: buyer)
        extended.market?.signings = nil
        XCTAssertEqual(try extended.tradeValue(asset, from: owner, for: buyer), renewed, accuracy: 1e-9)

        game.market?.phase = .camp
        game.week = 24
        XCTAssertEqual(try game.tradeValue(asset, from: owner, for: buyer), expected, accuracy: 1e-9)

        game.market?.phase = .season
        game.year += 1
        game.week = 1
        let openingValue = deal.tradeSurplus(annualValue: game.evaluation(of: player, for: buyer).estimate, extension: nil)
        XCTAssertEqual(try game.tradeValue(asset, from: owner, for: buyer), openingValue, accuracy: 1e-9)

        let clubs = game.clubs
        game.market?.recordActiveWeek(1, clubs: clubs)
        game.week = 2
        let remaining = try XCTUnwrap(game.market?.contracts[player.id])
        XCTAssertLessThan(remaining.current, deal.current)
        let afterOpening = remaining.tradeSurplus(annualValue: game.evaluation(of: player, for: buyer).estimate,
                                                 extension: nil, firstSeasonShare: 17.0 / 18.0)
        XCTAssertEqual(try game.tradeValue(asset, from: owner, for: buyer), afterOpening, accuracy: 1e-9)
        game.market?.signings = nil
        XCTAssertGreaterThan(try game.tradeValue(asset, from: owner, for: buyer), afterOpening)
    }

    func testBothClubsPriceAnExtensionAndCheckItsLastSalary() throws {
        var game = Career(seed: 114)
        let home = game.openings[0], away = (home + 1) % game.clubs.count
        try game.acceptJob(home)
        let p = game.clubs[home].depth(at: .qb)[0], q = game.clubs[away].depth(at: .qb)[0]
        let first = try Deal(annual: 10_000, years: 1, guaranteed: 0, shape: .even)
        let cheap = try Deal(annual: 4_000, years: 7, guaranteed: 28_000, shape: .even)
        let costly = try Deal(annual: 40_000, years: 7, guaranteed: 280_000, shape: .even)
        game.market?.contracts[p.id] = first
        let sent = TradeAssets(players: [p.id]), acquired = TradeAssets(players: [q.id])
        for observer in [home, away] {
            game.market?.extensions[p.id] = cheap
            let favorable = try game.tradeValue(sent, from: home, for: observer)
            game.market?.extensions[p.id] = costly
            XCTAssertGreaterThan(favorable, try game.tradeValue(sent, from: home, for: observer))
        }
        let tag = TradeProposal(id: 4, buyer: home, seller: away, offered: sent, wanted: acquired, year: game.year, week: game.week)
        var dead = Array(repeating: 0, count: 8)
        dead[7] = LeagueMarket.standardCap - 39_999
        game.market?.dead[away] = dead
        let review = try game.assess(tag)
        XCTAssertFalse(review.feasible)
        XCTAssertTrue(review.reason.contains(game.clubs[away].name))
        game.market?.extensions[p.id] = cheap
        XCTAssertTrue(try game.assess(tag).feasible)
    }

    func testAcceptingACallKeepsOnlyOffersWithAssetsAndRoom() throws {
        var game = Career(seed: 11)
        let user = game.openings[2]
        try game.acceptJob(user)
        let rivals = Array(game.clubs.indices.filter { $0 != user }.prefix(3))
        let reserve = try XCTUnwrap(game.clubs[user].depth(at: .qb).last)
        let tackle = try XCTUnwrap(game.clubs[user].depth(at: .ot).last)
        let pick = try XCTUnwrap(game.availablePicks(rivals[0]).first)
        func offer(_ id: UInt64, buyer: Int, wanted: Athlete, sendPick: Bool = false) throws -> TradeProposal {
            let back = try XCTUnwrap(game.clubs[buyer].depth(at: wanted.position).last)
            return TradeProposal(id: id, buyer: buyer, seller: user,
                offered: TradeAssets(players: [back.id], picks: sendPick ? [pick.id] : []),
                wanted: TradeAssets(players: [wanted.id]), year: game.year, week: game.week)
        }
        let winner = try offer(1, buyer: rivals[0], wanted: reserve, sendPick: true)
        let samePlayer = try offer(2, buyer: rivals[1], wanted: reserve)
        let samePick = try offer(3, buyer: rivals[0], wanted: tackle, sendPick: true)
        let separate = try offer(4, buyer: rivals[2], wanted: tackle)
        let calls = [winner, samePlayer, samePick, separate]
        let deal = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        for call in calls {
            for id in call.wanted.players + call.offered.players { game.market?.contracts[id] = deal }
        }
        game.tradeInbox = calls
        XCTAssertEqual(game.availableTradeCalls, calls)
        try game.submitTrade(winner)
        XCTAssertEqual(game.tradeInbox, [separate])
        XCTAssertThrowsError(try game.submitTrade(samePlayer))
        XCTAssertThrowsError(try game.submitTrade(samePick))

        game.tradeInbox = calls
        game.prepareManagement()
        XCTAssertEqual(game.tradeInbox, [separate])
        game.market?.dead[rivals[2]] = [LeagueMarket.standardCap]
        XCTAssertTrue(game.availableTradeCalls.isEmpty)
        XCTAssertThrowsError(try game.submitTrade(separate))
        game.market?.dead[rivals[2]] = []
        XCTAssertEqual(game.availableTradeCalls, [separate])
        game.week = 10
        XCTAssertTrue(game.availableTradeCalls.isEmpty)
        XCTAssertThrowsError(try game.submitTrade(separate))
    }

    func testTradeOfferIdentifiesAcquiredAndDuplicateRoundPicks() {
        var game = Career(seed: 11)
        let own = PickRight(year: game.year + 2, round: 2, original: 3, owner: 3)
        let acquired = PickRight(year: own.year, round: own.round, original: 4, owner: 3)
        let label = "\(own.year) round 2"
        game.pickRights = [own]
        XCTAssertEqual(game.tradeOfferPickLabel(own), label)
        game.pickRights?.append(acquired)
        XCTAssertEqual(game.tradeOfferPickLabel(own), "\(label) (\(game.clubs[3].name))")
        XCTAssertEqual(game.tradeOfferPickLabel(acquired), "\(label) (\(game.clubs[4].name))")
        game.pickRights = [acquired]
        XCTAssertEqual(game.tradeOfferPickLabel(acquired), "\(label) (\(game.clubs[4].name))")
    }

    func testChangingAPlayersDealWithdrawsAnEarlierCall() throws {
        var game = Career(seed: 27)
        let user = game.openings[0], other = (user + 1) % game.clubs.count
        try game.acceptJob(user)
        let p = try XCTUnwrap(game.clubs[user].players.first { $0.position == .rb })
        let q = try XCTUnwrap(game.clubs[other].players.first { $0.position == .rb })
        game.market?.contracts[p.id] = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even)
        let proposal = TradeProposal(id: 3, buyer: other, seller: user, offered: TradeAssets(players: [q.id]),
                                     wanted: TradeAssets(players: [p.id]), year: game.year, week: game.week)
        game.tradeInbox = [proposal]
        let terms = try Deal(annual: 15_000, years: 2, guaranteed: 30_000, shape: .even)
        try game.offerExtension(p.id, deal: terms)
        XCTAssertEqual(game.tradeInbox, [])
        XCTAssertThrowsError(try game.submitTrade(proposal))
        // Historic calls from a save that predates extension pricing must be requoted once.
        game.tradeInbox = [proposal]
        game.prepareManagement()
        XCTAssertEqual(game.tradeInbox, [])
        var quoted = proposal
        quoted.pricedExtensions = [p.id: terms]
        game.tradeInbox = [quoted]
        game.prepareManagement()
        XCTAssertEqual(game.tradeInbox, [quoted])
    }
}
