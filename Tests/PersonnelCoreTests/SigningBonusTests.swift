import XCTest
@testable import PersonnelCore

final class SigningBonusTests: XCTestCase {
    func testMultiYearGuaranteeIsPartlyABonusChargedEvenlyAndSpedUpByARelease() throws {
        var deal = try Deal(annual: 20_000, years: 4, guaranteed: 40_000, shape: .even)
        // Cap numbers do not change: the bonus is part of each year's charge.
        XCTAssertEqual(deal.salaries, [20_000, 20_000, 20_000, 20_000])
        XCTAssertEqual(deal.proration, [6_000, 6_000, 6_000, 6_000])
        XCTAssertEqual(deal.remainingProration, 24_000)
        // Cut now: the whole bonus lands this year, and the rest of the guarantee (16,000) runs against salary.
        XCTAssertEqual(deal.releaseCharges, [24_000 + 14_000, 2_000, 0, 0])
        XCTAssertEqual(deal.releaseCharges.reduce(0, +), deal.guaranteed)
        deal.payYear()
        deal.payYear()
        // Two years in, the guaranteed salary is spent but half the bonus is still to be charged.
        XCTAssertEqual(deal.guaranteed, 12_000)
        XCTAssertEqual(deal.releaseCharges, [12_000, 0])
        deal.payYear()
        deal.payYear()
        XCTAssertEqual(deal.guaranteed, 0)
        XCTAssertNil(deal.proration)
    }

    func testOneYearDealsAndLongTermsKeepTheirLimits() throws {
        let single = try Deal(annual: 5_000, years: 1, guaranteed: 5_000, shape: .even)
        XCTAssertNil(single.proration)
        XCTAssertEqual(single.releaseCharges, [5_000])
        let long = try Deal(annual: 30_000, years: 7, guaranteed: 100_000, shape: .back)
        XCTAssertEqual(long.proration?.count, 7)
        XCTAssertEqual(long.proration?.suffix(2), [0, 0], "A bonus is charged over at most five years.")
        for (share, salary) in zip(long.proration ?? [], long.salaries) { XCTAssertLessThanOrEqual(share, salary) }
        XCTAssertLessThanOrEqual(long.remainingProration, long.guaranteed)
    }

    func testWeeklyPayChargesTheSeasonsShareAndOlderDealsLoadWithoutABonus() throws {
        var deal = try Deal(annual: 18_000, years: 3, guaranteed: 30_000, shape: .even)
        let share = try XCTUnwrap(deal.proration?.first)
        _ = deal.earnSalary(through: 9)
        XCTAssertEqual(deal.current, 9_000)
        XCTAssertEqual(deal.proration?.first, share / 2)
        XCTAssertGreaterThanOrEqual(deal.guaranteed, deal.remainingProration)
        // A saved deal from before signing bonuses has no proration and keeps its old release schedule.
        var old = try Deal(annual: 18_000, years: 3, guaranteed: 30_000, shape: .even)
        old.proration = nil
        let restored = try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(old))
        XCTAssertNil(restored.proration)
        XCTAssertEqual(restored.releaseCharges, [18_000, 12_000, 0])
    }

    func testReleasingAnAgreedExtensionChargesItsBonusNow() throws {
        var career = Career(seed: 349)
        try career.acceptJob(career.openings[0])
        var market = try XCTUnwrap(career.market)
        market.dead[4] = nil
        let current = try Deal(annual: 10_000, years: 1, guaranteed: 0, shape: .even)
        let agreed = try Deal(annual: 20_000, years: 3, guaranteed: 30_000, shape: .even)
        market.chargeRelease(current, club: 4)
        market.chargeRelease(agreed, club: 4, offset: current.years)
        XCTAssertEqual(market.dead[4]?.first, agreed.remainingProration)
        XCTAssertEqual(market.dead[4]?.reduce(0, +), agreed.guaranteed)
    }

    /// Camp cuts and release offers price a player by what his release would really charge, so a club that cuts a
    /// player with an agreed extension is never surprised by the extension's bonus.
    func testAPlayersReleasePriceIncludesHisAgreedExtensionsBonus() throws {
        var career = Career(seed: 349)
        try career.acceptJob(career.openings[0])
        var market = try XCTUnwrap(career.market)
        let club = career.clubs[4]
        let player = try XCTUnwrap(club.players.first)
        market.contracts[player.id] = try Deal(annual: 10_000, years: 1, guaranteed: 0, shape: .even)
        market.extensions[player.id] = try Deal(annual: 20_000, years: 3, guaranteed: 30_000, shape: .even)
        let priced = market.releaseCharges(for: player.id)
        let before = market.dead[club.id] ?? []
        market.recordRelease(player, from: club)
        let after = market.dead[club.id] ?? []
        let charged = after.indices.map { after[$0] - (before.indices.contains($0) ? before[$0] : 0) }
        XCTAssertEqual(priced, charged)
        XCTAssertGreaterThan(priced.first ?? 0, 0)
    }
}
