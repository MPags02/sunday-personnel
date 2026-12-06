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
    func testAttachedCallWeightsEachRouteByItsExpectedWindow() throws {
        let teams = Career(seed: 64_513).clubs
        var offense = teams[0]
        let neutral = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 80)
        offense.plan.opponentRead = Dictionary(uniqueKeysWithValues: teams[1].players.map { ($0.id, neutral) })
        let roster = try AvailableRoster(offense), opponent = try AvailableRoster(teams[1])
        var unit = roster.offensiveUnit(twoEnds: true, wear: [:])
        let endSkills = Skills(power: 75, speed: 65, technique: 75, awareness: 75, hands: 75, stamina: 80)
        unit[9].skills = endSkills
        unit[10].skills = endSkills

        let draws = 500
        for technique in [75.0, 92.0] {
            unit[9].skills.technique = technique
            var attached = 0, firstEnd = 0
            for draw in 0..<draws {
                var group = Formation(attackers: roster, defenders: opponent, nickel: true, heavy: true,
                                      targetDraw: (Double(draw) + 0.5) / Double(draws), leftEdge: true,
                                      offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
                let attachedCall = [unit[9].id, unit[10].id].contains(group.target.id)
                group.callFirstRoute(for: .quick)
                XCTAssertEqual([unit[9].id, unit[10].id].contains(group.target.id), attachedCall)
                if attachedCall {
                    attached += 1
                    if group.target.id == unit[9].id { firstEnd += 1 }
                    XCTAssertEqual(group.corner.id, group.defense[6].id)
                }
            }
            XCTAssertEqual(attached, 220)
            // At speed 65 both ordinary depth windows have the same forecast.
            let firstWeight = 0.20 * Passing.ordinaryRouteSeparation(unit[9].skills, deep: false)
            let otherWeight = 0.24 * Passing.ordinaryRouteSeparation(unit[10].skills, deep: false)
            XCTAssertEqual(Double(firstEnd), Double(attached) * firstWeight / (firstWeight + otherWeight), accuracy: 1)
        }
    }
}
