import XCTest
@testable import PersonnelCore

final class QuarterbackSalaryCurveTests: XCTestCase {
    /// Above starter level a quarterback's price rises like other premium positions: each grade adds less than the last.
    func testEachGradeAboveStarterAddsLessToAQuarterbacksPrice() throws {
        let club = Career(seed: 234_001).clubs[0]
        var passer = try XCTUnwrap(club.depth(at: .qb).first)
        var rusher = try XCTUnwrap(club.depth(at: .edge).first)
        passer.age = 27
        passer.weeksOut = 0
        rusher.age = 27
        rusher.weeksOut = 0
        func annual(_ player: Athlete, _ grade: Double) -> Int {
            Evaluation.annualEstimate(for: player, grade: grade, opportunity: 1, cap: LeagueMarket.standardCap)
        }
        // Starter pay and the scale below it are unchanged: the same shape as an edge rusher at twice the salary.
        XCTAssertEqual(annual(passer, 78), Position.qb.starterSalary)
        for grade in [60.0, 70, 75] {
            XCTAssertEqual(Double(annual(passer, grade)), Double(annual(rusher, grade)) * 2, accuracy: 100, "grade \(grade)")
        }
        let prices = [78.0, 82, 86, 90, 94, 98].map { annual(passer, $0) }
        let steps = zip(prices, prices.dropFirst()).map { $1 - $0 }
        XCTAssertTrue(steps.allSatisfy { $0 > 0 })
        XCTAssertTrue(zip(steps, steps.dropFirst()).allSatisfy { $1 < $0 }, "\(steps)")
        // The best passer is still the most expensive player a club can sign, but not a third of the cap.
        let best = Double(annual(passer, 99)) / Double(LeagueMarket.standardCap)
        XCTAssertGreaterThan(best, Double(annual(rusher, 99)) / Double(LeagueMarket.standardCap))
        XCTAssertLessThan(best, 0.25)
    }
}
