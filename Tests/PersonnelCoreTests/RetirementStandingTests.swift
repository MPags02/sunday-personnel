import XCTest
@testable import PersonnelCore

/// A veteran's fringe standing for retirement comes from the public read of him, never his true overall.
final class RetirementStandingTests: XCTestCase {
    func testFringeTermFollowsTheStandingAndNotTheTrueOverall() throws {
        let game = Career(seed: 622)
        var veteran = try XCTUnwrap(game.clubs[2].depth(at: .lb).first)
        veteran.age = 31
        for level in [50.0, 60.0, 75.0] {
            var player = veteran
            player.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
            // The same standing gives the same chance whatever his true overall.
            XCTAssertEqual(DevelopmentWork.retirementChance(player, shareAway: 1, fieldSnaps: 0, standing: 48),
                           DevelopmentWork.retirementChance(veteran, shareAway: 1, fieldSnaps: 0, standing: 48), accuracy: 1e-12)
            XCTAssertEqual(DevelopmentWork.retirementChance(player, shareAway: 1, fieldSnaps: 0, standing: 70),
                           DevelopmentWork.retirementChance(veteran, shareAway: 1, fieldSnaps: 0, standing: 70), accuracy: 1e-12)
        }
        XCTAssertGreaterThan(DevelopmentWork.retirementChance(veteran, shareAway: 1, fieldSnaps: 0, standing: 48),
                             DevelopmentWork.retirementChance(veteran, shareAway: 1, fieldSnaps: 0, standing: 70))
        var young = veteran
        young.age = 26
        XCTAssertEqual(DevelopmentWork.retirementChance(young, shareAway: 1, fieldSnaps: 0, standing: 40),
                       DevelopmentWork.retirementChance(young, shareAway: 1, fieldSnaps: 0, standing: 80), "The fringe term starts after 27.")
    }
    /// #567: a full-time regular the league rates as a starter almost never retires on age alone, a veteran who lost
    /// his job goes sooner, and the years tell on everyone in the end.
    func testAStarterWhoStillHoldsHisJobRarelyRetires() throws {
        let game = Career(seed: 622)
        var veteran = try XCTUnwrap(game.clubs[2].depth(at: .lb).first)
        func chance(_ snaps: Int, _ standing: Int) -> Double {
            DevelopmentWork.retirementChance(veteran, shareAway: 0, fieldSnaps: snaps, standing: standing)
        }
        veteran.age = 34
        let star = chance(1_000, 90), regular = chance(1_000, 72), fading = chance(1_000, 60)
        let benchedStar = chance(0, 90), benchedFringe = chance(0, 50)
        XCTAssertLessThan(star, 0.03)
        XCTAssertGreaterThan(star, 0, "Even a star can walk away.")
        XCTAssertLessThan(star, regular)
        XCTAssertLessThan(regular, fading)
        XCTAssertEqual(fading, 0.18, accuracy: 1e-9, "A regular the league no longer rates keeps the plain age term.")
        XCTAssertEqual(benchedStar, fading, accuracy: 1e-9, "A star who missed the year has a job to come back to, at his age's odds.")
        XCTAssertGreaterThan(benchedFringe, benchedStar, "A fringe veteran nobody played is as good as between jobs.")
        XCTAssertGreaterThan(chance(0, 66), benchedStar)
        XCTAssertLessThan(chance(300, 90), benchedStar)
        XCTAssertGreaterThan(chance(300, 90), star)
        // The years tell in the end: the same star's chance rises every season past 35.
        var last = star
        for age in 36...40 {
            veteran.age = age
            let next = chance(1_000, 90)
            XCTAssertGreaterThan(next, last + 0.04)
            last = next
        }
        veteran.age = 41
        XCTAssertEqual(chance(1_000, 99), 1)
        // A young reserve is not pushed out by a season on the bench.
        veteran.age = 27
        XCTAssertEqual(chance(0, 40), 0)
        // A quarterback's clock runs four years later.
        veteran.age = 38
        veteran.position = .qb
        XCTAssertLessThan(chance(1_000, 90), 0.03)
    }

    /// #567: a retiring player forfeits unpaid salary, guaranteed or not. Only unpaid signing bonus stays on the cap.
    func testARetirementChargesOnlyTheUnpaidSigningBonus() throws {
        var market = try XCTUnwrap(Career(seed: 622).market)
        let deal = try Deal(annual: 20_000, years: 4, guaranteed: 40_000, shape: .even)
        let agreed = try Deal(annual: 10_000, years: 2, guaranteed: 5_000, shape: .even)
        let bonus = deal.remainingProration + agreed.remainingProration
        XCTAssertGreaterThan(bonus, 0)
        XCTAssertLessThan(bonus, deal.releaseCharges.reduce(0, +), "A release would also charge his guaranteed salary.")
        let before = market.dead[3] ?? []
        market.chargeRetirement(deal, agreed: agreed, club: 3)
        let after = market.dead[3] ?? []
        XCTAssertEqual((after.first ?? 0) - (before.first ?? 0), bonus)
        XCTAssertEqual(Array(after.dropFirst()), Array(before.dropFirst()), "Nothing is pushed onto later caps.")
        let untouched = market.dead[4]
        market.chargeRetirement(try Deal(annual: 900, years: 1, guaranteed: 900, shape: .even), agreed: nil, club: 4)
        XCTAssertEqual(market.dead[4], untouched, "A one-year deal has no bonus left to charge.")
    }
}
