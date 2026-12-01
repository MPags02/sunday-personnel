import XCTest
@testable import PersonnelCore

final class SalaryComparableTests: XCTestCase {
    private func value(_ player: Athlete, at grade: Double, in ledger: LeagueMarket) -> Valuation {
        let pay = Evaluation.annualEstimate(for: player, grade: grade, opportunity: 0.85, cap: ledger.cap)
        return Valuation(estimate: pay, projectedGrade: grade, expectedRole: 0.85, fit: "", evidence: "")
    }

    func testSparseAndEmptyNeighborsKeepTheClubScaleAndLimitWhichDealsAreCited() throws {
        var game = Career(seed: 67304)
        try game.acceptJob(game.openings[0])
        var ledger = try XCTUnwrap(game.market)
        let back = try XCTUnwrap(game.clubs[0].depth(at: .rb).first)
        let supported = SalaryComparable(median: 17_009, count: 14, cap: ledger.cap)
        ledger.comparables = ["RB-11": supported, "RB-12": SalaryComparable(median: 50_000, count: 2, cap: ledger.cap)]
        func quote(_ grade: Double) -> (pay: Int, deals: Int)? {
            ledger.comparablePay(for: back, value: value(back, at: grade, in: ledger), durability: 1)
        }
        XCTAssertEqual(quote(95.99)?.deals, 14)
        XCTAssertEqual(quote(96.01)?.deals, 14)
        XCTAssertLessThanOrEqual(try XCTUnwrap(quote(96.01)?.pay) - (try XCTUnwrap(quote(95.99)?.pay)), 50)
        XCTAssertNil(quote(100))
        ledger.comparables = ["RB-11": SalaryComparable(median: 12_000, count: 2, cap: ledger.cap)]
        XCTAssertNil(quote(91.5))
        ledger.comparables = nil
        XCTAssertNil(quote(96))
    }

    func testMoreFootballValueNeverLowersPayAcrossPopulatedOrMissingGradeBands() throws {
        var game = Career(seed: 84217)
        try game.acceptJob(game.openings[0])
        var ledger = try XCTUnwrap(game.market)
        for position in Position.allCases {
            let player = try XCTUnwrap(game.clubs[0].depth(at: position).first)
            // Force real conflicting evidence: an expensive upper-middle band, inexpensive
            // next band, then no sample at the top. This also exercises curved positional pay.
            ledger.comparables = [
                "\(position.rawValue)-9": SalaryComparable(median: 1_200, count: 3, cap: ledger.cap),
                "\(position.rawValue)-10": SalaryComparable(median: 80_000, count: 7, cap: ledger.cap),
                "\(position.rawValue)-11": SalaryComparable(median: 1_000, count: 10, cap: ledger.cap)
            ]
            for health in [1.0, 0.91] {
                var last = 0
                for tenth in 600...1040 {
                    let grade = Double(tenth) / 10
                    let local = value(player, at: grade, in: ledger)
                    let base = max(750, Int(Double(local.estimate) * health / 50) * 50)
                    let quote = ledger.comparablePay(for: player, value: local, durability: health)
                    let pay = quote?.pay ?? base
                    XCTAssertGreaterThanOrEqual(pay, last, "\(position.rawValue) at \(grade)")
                    XCTAssertEqual(pay % 50, 0)
                    last = pay
                }
            }
        }
    }
}
