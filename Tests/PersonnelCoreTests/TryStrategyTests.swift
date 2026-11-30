import XCTest
@testable import PersonnelCore

final class TryStrategyTests: XCTestCase {
    func testExpiredClockComparesWinningTryWithKickingToReachOvertime() {
        func two(_ margin: Int, kicker: Double, offense: Double, aggression: Double = 0.90) -> Bool {
            TryStrategy.goesForTwo(afterSix: margin, quarter: 4, seconds: 0, timeouts: 0,
                                   opponentTimeouts: 0, aggression: aggression, kickChance: kicker,
                                   twoChance: offense, lastChance: true)
        }
        XCTAssertTrue(two(-2, kicker: 0.98, offense: 0.35))
        XCTAssertFalse(two(0, kicker: 0.90, offense: 0.65))
        XCTAssertFalse(two(-1, kicker: 0.98, offense: 0.50))
        XCTAssertTrue(two(-1, kicker: 0.87, offense: 0.50))
        XCTAssertTrue(two(-1, kicker: 0.98, offense: 0.61))
        XCTAssertFalse(two(-1, kicker: 0.98, offense: 0.52, aggression: 0.3))
    }

    func testReplyTouchdownWithMinutesLeftCanEndOvertimeOnTheTry() {
        func two(_ margin: Int, offense: Double) -> Bool {
            TryStrategy.goesForTwo(afterSix: margin, quarter: 5, seconds: 263, timeouts: 2,
                opponentTimeouts: 2, aggression: 0.8, kickChance: 0.96, twoChance: offense, lastChance: true)
        }
        XCTAssertTrue(two(-2, offense: 0.30))
        XCTAssertFalse(two(-1, offense: 0.43))
        XCTAssertTrue(two(-1, offense: 0.61))
        XCTAssertFalse(two(0, offense: 0.61))
    }

    func testKickCanProtectAFieldGoalLeadWithTimeForTheOpponentToAnswer() {
        func two(_ margin: Int) -> Bool {
            TryStrategy.goesForTwo(afterSix: margin, quarter: 4, seconds: 360, timeouts: 2,
                opponentTimeouts: 2, aggression: 0.55, kickChance: 0.95, twoChance: 0.50, lastChance: false)
        }
        XCTAssertTrue(two(1))
        XCTAssertFalse(two(2))
        XCTAssertTrue(two(5))
    }

    func testSameTeamCanTakeTheLeadLateAndKickToTieWithTimeForAnAnswer() {
        func two(seconds: Int) -> Bool {
            TryStrategy.goesForTwo(afterSix: -1, quarter: 4, seconds: seconds, timeouts: 2,
                opponentTimeouts: 2, aggression: 0.68, kickChance: 0.94, twoChance: 0.53, lastChance: false)
        }
        XCTAssertTrue(two(seconds: 90))
        XCTAssertFalse(two(seconds: 360))
        XCTAssertFalse(two(seconds: 720))
    }

    func testLiveProtectionRunnerAndCoverageSupplyBothGoalLineChances() throws {
        let world = Career(seed: 38991)
        func strength(_ club: GameClub, _ rating: Double) throws -> AvailableRoster {
            var edited = club
            for i in edited.players.indices {
                edited.players[i].skills = Skills(power: rating, speed: rating, technique: rating, awareness: rating,
                                                  hands: rating, stamina: 80)
            }
            return try AvailableRoster(edited)
        }
        func matchup(offense: Double, defense: Double) throws -> Conversion.GoalLineMatchup {
            var draw = RandomSource(seed: 663)
            return try Conversion.GoalLineMatchup(scoring: strength(world.clubs[0], offense),
                defending: strength(world.clubs[1], defense), quarter: 4, seconds: 100,
                margin: -8, wear: [:], draw: &draw)
        }
        let strong = try matchup(offense: 88, defense: 55)
        let neutral = try matchup(offense: 70, defense: 70)
        let weak = try matchup(offense: 55, defense: 88)
        XCTAssertGreaterThan(strong.passChance, neutral.passChance)
        XCTAssertGreaterThan(neutral.passChance, weak.passChance)
        XCTAssertGreaterThan(strong.rushChance, neutral.rushChance)
        XCTAssertGreaterThan(neutral.rushChance, weak.rushChance)
        XCTAssertGreaterThan(strong.successChance - weak.successChance, 0.25)
        XCTAssertEqual(neutral.successChance, neutral.passShare * neutral.passChance + (1 - neutral.passShare) * neutral.rushChance, accuracy: 0.00001)
    }

    func testConvertedMarginExplainsTheCoachsAimEvenWhenTheTryFails() {
        XCTAssertEqual(TryCall(afterSix: -8, goForTwo: true).purpose, "A touchdown would tie before the try")
        XCTAssertEqual(TryCall(afterSix: -8, goForTwo: false).purpose, "Stay a touchdown and kick away")
        XCTAssertEqual(TryCall(afterSix: -10, goForTwo: true).purpose, "Get within 1 score")
        XCTAssertEqual(TryCall(afterSix: 1, goForTwo: true).purpose, "A field goal would tie")
        XCTAssertNil(TryCall(afterSix: 18, goForTwo: false).purpose)
    }
}
