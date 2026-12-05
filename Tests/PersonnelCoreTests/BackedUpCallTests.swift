import XCTest
@testable import PersonnelCore

final class BackedUpCallTests: XCTestCase {
    func testBackedUpCoordinatorLeansOnTheRunMostOnEarlyDownsNearHisGoalLine() {
        let coach = StaffPlan(offense: .spread, defense: .quarters)
        func rate(spot: Int, down: Int = 1, distance: Int = 10, quarter: Int = 2, seconds: Int = 600,
                  margin: Int = 0, staff: StaffPlan? = nil) -> Double {
            (staff ?? coach).passCallRate(quarter: quarter, seconds: seconds, margin: margin, down: down,
                                          distance: distance, trailingTimeouts: 2, spot: spot)
        }
        // With room in front of the goal line the call is the usual one.
        for spot in [10, 20, 50, 80] {
            XCTAssertEqual(rate(spot: spot), coach.passCallRate(quarter: 2, seconds: 600, margin: 0, down: 1,
                                                               distance: 10, trailingTimeouts: 2))
        }
        // The nearer the goal line, the more often he runs.
        for spot in 1..<10 {
            XCTAssertLessThan(rate(spot: spot), rate(spot: spot + 1), "spot \(spot)")
        }
        XCTAssertLessThan(rate(spot: 2), rate(spot: 50) - 0.12)
        // Third and long still needs a throw past the sticks, so the call moves less.
        let earlyCut = rate(spot: 2) - rate(spot: 50)
        let thirdCut = rate(spot: 2, down: 3, distance: 9) - rate(spot: 50, down: 3, distance: 9)
        XCTAssertLessThan(earlyCut, thirdCut)
        XCTAssertLessThan(thirdCut, 0)
        // An aggressive caller gives up less of his passing game.
        let bold = StaffPlan(offense: .spread, defense: .quarters, aggression: 0.9)
        let careful = StaffPlan(offense: .spread, defense: .quarters, aggression: 0.1)
        XCTAssertGreaterThan(rate(spot: 3, staff: bold) - rate(spot: 50, staff: bold),
                             rate(spot: 3, staff: careful) - rate(spot: 50, staff: careful))
        // Trailing late, the clock overrules the caution: he throws more than he would on an ordinary first down.
        XCTAssertGreaterThan(rate(spot: 3, quarter: 4, seconds: 50, margin: -6), rate(spot: 50) + 0.1)
        XCTAssertLessThan(rate(spot: 50, quarter: 4, seconds: 50, margin: -6) - rate(spot: 3, quarter: 4, seconds: 50, margin: -6),
                          rate(spot: 50) - rate(spot: 3))
    }

    func testBackedUpDropbacksAreQuickGameWithoutAVerticalShot() throws {
        let clubs = Career(seed: 24_517).clubs
        var backed = 0, backedQuick = 0, open = 0, openQuick = 0
        for index in 0..<192 {
            let home = clubs[index % 32], away = clubs[(index + 11) % 32]
            var game = try FootballGame(home: home, away: away, seed: UInt64(64_031 + index))
            var calls = [Int: PassMatchup]()
            game.observePass = { _, id, matchup, _ in calls[id] = matchup }
            let dropbacks: Set<PlayKind> = [.completion, .incompletion, .interception, .sack, .scramble, .fumble]
            for event in game.finish().events where event.down <= 2 && event.pressureResponse == nil
                && event.passerID != nil && dropbacks.contains(event.kind) {
                guard let attack = event.attack, let matchup = calls[event.id] else { continue }
                let scheme = (event.offenseID == home.id ? home : away).plan.offense
                guard scheme != .quick else { continue }
                if event.spot <= 5 {
                    backed += 1
                    if attack == .quick {
                        backedQuick += 1
                        XCTAssertNil(matchup.verticalCall, "play \(event.id)")
                    }
                } else if (21...80).contains(event.spot) {
                    open += 1
                    if attack == .quick { openQuick += 1 }
                }
            }
        }
        // Away from his goal line the coordinator mixes his concepts by situation (#325): the quick game is one of
        // them, but far less often than backed up.
        XCTAssertGreaterThan(open, 3_000)
        XCTAssertGreaterThan(openQuick, 0)
        XCTAssertGreaterThan(Double(backedQuick) / Double(backed), Double(openQuick) / Double(open) + 0.25)
        XCTAssertGreaterThan(backed, 40)
        XCTAssertGreaterThan(backedQuick * 3, backed)
    }
}
