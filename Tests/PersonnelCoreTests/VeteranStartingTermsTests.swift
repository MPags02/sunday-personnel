import XCTest
@testable import PersonnelCore

final class VeteranStartingTermsTests: XCTestCase {
    func testAStartingJobCanTradeAnnualPayForAffordableLongerSecurity() throws {
        var game = Career(seed: 1138)
        try game.acceptJob(game.openings[0])
        let club = game.clubs[try XCTUnwrap(game.userClub)]
        var receiver = try XCTUnwrap(club.depth(at: .wr).first)
        receiver.age = 30
        var market = try XCTUnwrap(game.market)
        market.phase = .freeAgency
        var season = PlayerLine()
        season.snaps = 840
        market.lastSeason[receiver.id] = season
        let short = try Deal(annual: 15_000, years: 2, guaranteed: 22_200, shape: .even)
        let agent = Valuation(estimate: 14_000, projectedGrade: 82, expectedRole: 1, fit: "", evidence: "")
        func choice(estimate: Int = 24_000, role: Double = 1, incumbent: Double = 71, agentEstimate: Int = 14_000,
                    room: [Int] = [40_000, 40_000, 40_000]) -> Deal? {
            let value = Valuation(estimate: estimate, projectedGrade: 85, expectedRole: role, fit: "", evidence: "")
            let personal = Valuation(estimate: agentEstimate, projectedGrade: 82, expectedRole: 1, fit: "", evidence: "")
            return RivalMarketSearch.veteranStartingTerms(short: short, years: 3, guaranteePercent: 74, player: receiver,
                club: club, incumbent: incumbent, value: value, agent: personal, room: room, market: market)
        }
        let longer = try XCTUnwrap(choice())
        XCTAssertEqual(longer.years, 3)
        XCTAssertLessThanOrEqual(longer.originalAnnual, short.originalAnnual)
        XCTAssertGreaterThan(longer.guaranteed, short.guaranteed)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: longer, to: receiver, club: club, value: agent),
                                    Evaluation.appeal(of: short, to: receiver, club: club, value: agent))
        XCTAssertTrue(longer.fits(room: [15_000, 15_000, 15_000]))
        XCTAssertNil(choice(room: [40_000, 40_000, 9_000]))
        let lowerAnnual = try XCTUnwrap(choice(room: [40_000, 40_000, 14_950]))
        XCTAssertEqual(lowerAnnual.originalAnnual, 14_950)
        XCTAssertGreaterThan(lowerAnnual.guaranteed, short.guaranteed)
        XCTAssertNil(choice(estimate: 9_000))
        XCTAssertNil(choice(agentEstimate: 45_000))
        XCTAssertNil(choice(incumbent: 84))
        XCTAssertNil(choice(role: 0.59))
        season.specialSnaps = 815
        market.lastSeason[receiver.id] = season
        XCTAssertNil(choice())
        market.lastSeason.removeValue(forKey: receiver.id)
        XCTAssertNil(choice())
    }

    func testThePlayerWeighsAnActualOpeningOfferAgainstHisMarketPrice() throws {
        var game = Career(seed: 1138)
        try game.acceptJob(game.openings[0])
        let club = game.clubs[try XCTUnwrap(game.userClub)]
        var receiver = try XCTUnwrap(club.depth(at: .wr).first)
        receiver.age = 30
        var market = try XCTUnwrap(game.market)
        market.phase = .freeAgency
        var film = PlayerLine()
        film.snaps = 840
        market.lastSeason[receiver.id] = film
        let value = Valuation(estimate: 24_000, projectedGrade: 85, expectedRole: 1, fit: "", evidence: "")
        let personal = Valuation(estimate: 14_000, projectedGrade: 82, expectedRole: 1, fit: "", evidence: "")
        let short = try Deal(annual: 15_000, years: 2, guaranteed: 12_600, shape: .even)
        let long = try XCTUnwrap(RivalMarketSearch.veteranStartingTerms(short: short, years: 3, guaranteePercent: 42,
            player: receiver, club: club, incumbent: 71, value: value, agent: personal, room: [30_000, 30_000, 30_000], market: market))
        let offered = Evaluation.appeal(of: long, to: receiver, club: club, value: personal)
        XCTAssertGreaterThanOrEqual(offered, market.acceptanceTarget(for: personal))
        XCTAssertLessThan(offered, Evaluation.appeal(of: short, to: receiver, club: club, value: personal))
    }

    func testShortFallbackConsumesTheSameRandomDrawAsThePreviousOffer() {
        var shortDraw = RandomSource(seed: 3811), fullDraw = shortDraw
        for _ in 0..<500 {
            XCTAssertEqual(shortDraw.integer(1...2), (fullDraw.integer(1...4) + 1) / 2)
        }
        XCTAssertEqual(shortDraw, fullDraw)
    }
}
