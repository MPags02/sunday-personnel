import XCTest
@testable import PersonnelCore

final class RosterFactoryTests: XCTestCase {
    func testOpeningBackfieldMixAllowsOccasionalVeteransAtEveryDepthRank() {
        var ages = [[Int]](repeating: [], count: Position.rb.rosterSize)
        for seed in 1...512 {
            var random = RandomSource(seed: UInt64(seed))
            let club = RosterFactory.club(id: 0, name: "Lake City", firstPlayerID: 1, random: &random)
            for (rank, back) in club.depth(at: .rb).enumerated() { ages[rank].append(back.age) }
        }
        for rank in ages {
            let sorted = rank.sorted()
            XCTAssertTrue((24...26).contains(sorted[sorted.count / 2]))
            let veterans = rank.filter { $0 >= 33 }.count
            XCTAssertGreaterThan(veterans, 0)
            XCTAssertLessThan(veterans, rank.count / 20)
        }
    }
}
