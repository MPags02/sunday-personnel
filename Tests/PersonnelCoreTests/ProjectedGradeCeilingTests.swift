import XCTest
@testable import PersonnelCore

final class ProjectedGradeCeilingTests: XCTestCase {
    /// Fit and film can lift a projection past 99. The salary curve stops at the top of the scale.
    func testAProjectionAboveTheScalePricesAtTheTopOfTheScale() throws {
        let club = Career(seed: 233_001).clubs[0]
        for position in [Position.qb, .edge, .wr, .p] {
            var player = try XCTUnwrap(club.depth(at: position).first)
            player.age = 27
            player.weeksOut = 0
            func annual(_ grade: Double) -> Int {
                Evaluation.annualEstimate(for: player, grade: grade, opportunity: 1, cap: LeagueMarket.standardCap)
            }
            XCTAssertLessThan(annual(98), annual(99), "\(position)")
            for grade in [99.5, 101, 103, 110] { XCTAssertEqual(annual(grade), annual(99), "\(position) at \(grade)") }
        }
        var passer = try XCTUnwrap(club.depth(at: .qb).first)
        passer.age = 27
        passer.weeksOut = 0
        // A full-time 99 passer is the most a quarterback can be valued at: about 36% of the cap.
        let top = Evaluation.annualEstimate(for: passer, grade: 103, opportunity: 1, cap: LeagueMarket.standardCap)
        XCTAssertLessThan(Double(top) / Double(LeagueMarket.standardCap), 0.37)
    }
}
