import XCTest
@testable import PersonnelCore

final class DraftClassTurnoverTests: XCTestCase {
    /// Backs wear out soonest, so a class brings more of them than of the other positions that hold the
    /// same number of roster spots (#330). The class itself stays the same size.
    func testAClassCarriesMoreBacksThanOtherPositionsWithTheSameRosterSpots() {
        let peers = Position.allCases.filter { $0 != .rb && $0.rosterSize == Position.rb.rosterSize }
        XCTAssertFalse(peers.isEmpty)
        var backs = 0, others = 0
        for seed: UInt64 in 1...60 {
            var random = RandomSource(seed: seed &* 7_919)
            let players = CollegeClass.generate(year: 2031, random: &random)
            XCTAssertEqual(players.count, 272)
            backs += players.filter { $0.athlete.position == .rb }.count
            others += players.filter { peers.contains($0.athlete.position) }.count
        }
        let ratio = Double(backs) / (Double(others) / Double(peers.count))
        XCTAssertGreaterThan(ratio, 1.15, "Backs per class against a same-sized position group: \(ratio)")
        XCTAssertLessThan(ratio, 1.5, "Backs per class against a same-sized position group: \(ratio)")
    }
}
