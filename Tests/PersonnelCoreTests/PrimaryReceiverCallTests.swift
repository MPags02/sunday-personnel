import XCTest
@testable import PersonnelCore

final class PrimaryReceiverCallTests: XCTestCase {
    func testAReceiverWhoCanWinHisRouteGetsMoreCalledReadsAgainstTheSameFront() throws {
        let teams = Career(seed: 64513).clubs
        let roster = try AvailableRoster(teams[0]), opponent = try AvailableRoster(teams[1])
        let actual = roster.offensiveUnit(twoEnds: false, wear: [:])
        var improved = actual
        improved[7].skills.hands = 96
        improved[7].skills.technique = 96
        improved[7].skills.speed = 96
        func calls(_ unit: [Athlete]) -> [Int: Int] {
            var result = [Int: Int]()
            for trial in 0..<250 {
                var group = Formation(attackers: roster, defenders: opponent, nickel: true, heavy: false,
                                      targetDraw: (Double(trial) + 0.5) / 250, leftEdge: true,
                                      offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
                let attached = group.target.position == .te
                group.callFirstRoute(for: .quick)
                XCTAssertEqual(group.target.position == .te, attached)
                result[group.target.id, default: 0] += 1
                let slot = unit.firstIndex(where: { $0.id == group.target.id })!
                XCTAssertEqual(group.corner.id, group.defense[slot < 9 ? slot : 6].id)
            }
            return result
        }
        let before = calls(actual), after = calls(improved)
        XCTAssertEqual(Set(after.keys), Set(actual[7...10].map(\.id)))
        XCTAssertGreaterThan(after[actual[7].id]!, before[actual[7].id]!)
    }
}
