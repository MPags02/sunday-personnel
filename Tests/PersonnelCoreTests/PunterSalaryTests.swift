import XCTest
@testable import PersonnelCore

final class PunterSalaryTests: XCTestCase {
    func testPriceAtStarterAndBelowKeepsTheEstablishedScaleWhilePremiumsStillRise() throws {
        let club = Career(seed: 88367).clubs[29]
        var punter = try XCTUnwrap(club.depth(at: .p).first)
        var kicker = try XCTUnwrap(club.depth(at: .k).first)
        punter.age = 27
        kicker.age = 27
        func annual(_ athlete: Athlete, _ grade: Double) -> Int {
            Evaluation.annualEstimate(for: athlete, grade: grade, opportunity: 1, cap: LeagueMarket.standardCap)
        }
        XCTAssertEqual(annual(punter, 60), 750)
        for grade in [65.0, 70, 75, 78] { XCTAssertEqual(annual(punter, grade), annual(kicker, grade)) }
        XCTAssertEqual(annual(punter, 78), 2_500)
        let rising = [78.0, 82, 86, 90, 94, 98, 99].map { annual(punter, $0) }
        XCTAssertTrue(zip(rising, rising.dropFirst()).allSatisfy { $0 < $1 })
        // A projection past the top of the scale prices as the top of the scale.
        XCTAssertEqual(annual(punter, 106), annual(punter, 99))
        XCTAssertLessThan(annual(punter, 98), annual(kicker, 98))

        let candidate = annual(punter, 98)
        let reserve = Evaluation.annualEstimate(for: punter, grade: 98, opportunity: 0.45, cap: LeagueMarket.standardCap)
        XCTAssertLessThan(reserve, candidate)
        punter.weeksOut = 6
        XCTAssertLessThan(annual(punter, 98), candidate)
    }

    func testUpdatedEstimatePreservesGuaranteedSalaryAndThePreviousSalaryTenderFloor() throws {
        var game = Career(seed: 88367)
        let team = game.openings[0]
        try game.acceptJob(team)
        let punter = try XCTUnwrap(game.clubs[team].depth(at: .p).first)
        var ledger = try XCTUnwrap(game.market)
        let signed = try Deal(annual: 8_272, years: 2, guaranteed: 13_000, shape: .even)
        ledger.contracts[punter.id] = signed
        ledger.frozenTagPrices = ["P": 4_000]
        game.market = ledger
        _ = game.evaluation(of: punter, for: team)
        XCTAssertEqual(game.market?.contracts[punter.id], signed)
        XCTAssertEqual(ledger.tagPrice(punter, clubs: game.clubs), 9_926)
    }
}
