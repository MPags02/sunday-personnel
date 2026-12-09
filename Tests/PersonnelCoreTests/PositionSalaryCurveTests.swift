import XCTest
@testable import PersonnelCore

final class PositionSalaryCurveTests: XCTestCase {
    /// Above starter pay every position prices each further grade for less than the last (#351).
    /// Before, only quarterbacks, tackles, corners and receivers did, so the best linebackers,
    /// centers, backs, safeties and edge rushers outgrew the positions with the smaller premium.
    func testEveryPositionAddsLessForEachGradeAboveStarterPay() throws {
        let club = Career(seed: 351_001).clubs[0]
        // The punter keeps his own flatter premium (PunterSalaryTests).
        for position in Position.allCases where position != .p {
            var player = try XCTUnwrap(club.depth(at: position).first, "\(position)")
            player.age = 27
            player.weeksOut = 0
            func annual(_ grade: Double) -> Int {
                Evaluation.annualEstimate(for: player, grade: grade, opportunity: 1, cap: LeagueMarket.standardCap)
            }
            // Starter pay itself is unchanged.
            XCTAssertEqual(annual(78), position.starterSalary, "\(position)")
            let prices = [78.0, 83, 88, 93, 98].map(annual)
            let steps = zip(prices, prices.dropFirst()).map { $1 - $0 }
            XCTAssertTrue(steps.allSatisfy { $0 > 0 }, "\(position) \(steps)")
            XCTAssertTrue(zip(steps, steps.dropFirst()).allSatisfy { $1 < $0 }, "\(position) \(steps)")
        }
    }

    /// The same grade above starter level is worth the same multiple of starter pay at every position
    /// except the punter, whose top market has its own flatter premium.
    func testTheTopOfEveryMarketIsTheSameMultipleOfStarterPay() throws {
        let club = Career(seed: 351_001).clubs[0]
        for position in Position.allCases where position != .p {
            var player = try XCTUnwrap(club.depth(at: position).first)
            player.age = 27
            player.weeksOut = 0
            let top = Evaluation.annualEstimate(for: player, grade: 95, opportunity: 1, cap: LeagueMarket.standardCap)
            XCTAssertEqual(Double(top) / Double(position.starterSalary), 1 + log(pow(50.0 / 33, 2.35)), accuracy: 0.03, "\(position)")
        }
    }
}
