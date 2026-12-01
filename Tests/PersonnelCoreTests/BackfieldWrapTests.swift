import XCTest
@testable import PersonnelCore

final class BackfieldWrapTests: XCTestCase {
    func testAnOpposingLinebackerSlowsAnExistingWrapOnlyAfterTheExchange() throws {
        let clubs = Career(seed: 10862).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[19]), defenders: try AvailableRoster(clubs[3]),
                              nickel: true, heavy: false, targetDraw: 0.4, leftEdge: true,
                              offensiveWear: [:], defensiveWear: [:])
        var alignment = RandomSource(seed: 12)
        let fit = RunFitArrival(in: group, track: .inside, space: 0.5, safetyDown: false, scraping: nil,
                                draw: &alignment)
        XCTAssertEqual(fit.defender.position, .lb)
        var stronger = group.back, lighter = group.back
        stronger.skills.power = 95
        lighter.skills.power = 50
        var strongYards = 0.0, lightYards = 0.0, losses = 0, clearances = 0
        for seed in UInt64(0)..<200 {
            var exchange = RandomSource(seed: seed)
            let approach = HandoffApproach(in: group, zone: false, optionGive: false, underCenter: true,
                                          tired: 0, random: &exchange)
            func yards(_ runner: Athlete, at depth: Double, original: Double = 4) -> Double {
                fit.travelThroughBackfieldWrap(at: depth, ordinary: original, approach: approach,
                                              runner: runner, pressed: false, tired: 0, seed: seed)
            }
            XCTAssertEqual(yards(stronger, at: -approach.depth - 0.1), 4)
            XCTAssertEqual(yards(stronger, at: 0.1), 4)
            XCTAssertEqual(yards(lighter, at: -2, original: 0), 0)
            let first = yards(stronger, at: -2), second = yards(lighter, at: -2)
            XCTAssertGreaterThanOrEqual(first, second)
            XCTAssertLessThanOrEqual(first, 4)
            strongYards += first
            lightYards += second
            if Int((-3 + yards(lighter, at: -3)).rounded()) < 0 { losses += 1 }
            if Int((-1 + yards(stronger, at: -1)).rounded()) >= 0 { clearances += 1 }
        }
        XCTAssertGreaterThan(strongYards, lightYards)
        XCTAssertGreaterThan(losses, 0)
        XCTAssertGreaterThan(clearances, 0)
    }
}
