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
