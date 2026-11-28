import XCTest
@testable import PersonnelCore

final class ContractTests: XCTestCase {
    func testMoneyShapesAndReleaseGuarantees() throws {
        for (shape, owed) in [(SalaryShape.front, 0), (.even, 2_000), (.back, 4_000)] {
            var deal = try Deal(annual: 10_000, years: 3, guaranteed: 12_000, shape: shape)
            XCTAssertEqual(deal.salaries.reduce(0,+), 30_000)
            deal.payYear()
            XCTAssertEqual(deal.releaseCharges.reduce(0,+), owed)
        }
        XCTAssertThrowsError(try Deal(annual: 10_000, years: 2, guaranteed: 25_000, shape: .even))
    }

    func testRosterAndCapChecksAndMarketSigning() throws {
        var career = Career(seed: 918)
        let id = career.openings[1]
        try career.acceptJob(id)
        let p = try XCTUnwrap(career.market?.freeAgents[0])
        let deal = try Deal(annual: 8_500, years: 1, guaranteed: 8_500, shape: .even)
        XCTAssertThrowsError(try career.makeOffer(to: p.id, deal: deal))
        let expendable = try XCTUnwrap(career.clubs[id].depth(at: .lb).last)
        let before = try XCTUnwrap(career.market).committed(career.clubs[id])
        let old = try XCTUnwrap(career.market?.contracts[expendable.id])
        try career.release(expendable.id)
        let after = try XCTUnwrap(career.market).committed(career.clubs[id])
        XCTAssertEqual(after, before - old.current + old.releaseCharges[0])
        let reserve = try XCTUnwrap(career.market?.freeAgents.min { $0.grade < $1.grade })
        let guarantee = try Deal(annual: 12_000, years: 1, guaranteed: 12_000, shape: .even)
        try career.makeOffer(to: reserve.id, deal: guarantee)
        try career.resolveMarketRound()
        XCTAssertTrue(career.clubs[id].players.contains { $0.id == reserve.id })
        XCTAssertFalse(career.market!.freeAgents.contains { $0.id == reserve.id })
        XCTAssertEqual(career.market?.contracts[reserve.id], guarantee)
    }
}
