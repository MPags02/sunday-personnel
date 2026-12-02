import XCTest
@testable import PersonnelCore

final class FinalSnapFieldGoalTests: XCTestCase {
    private let league = Career(seed: 27311)

    private func reach(_ kicker: Athlete) -> Int { Int(55 + kicker.skills.power / 6.5) }

    func testOnlyTheLastSnapStretchesAKickerToWhereHisLegStillCarries() throws {
        var checked = 0
        for club in league.clubs {
            let kicker = try XCTUnwrap(club.depth(at: .k).first)
            let ability = Placekicking(kicker)
            let past = ability.range + 1
            guard reach(kicker) > past else { continue }
            func tries(_ distance: Int = past, quarter: Int = 4, seconds: Int = 3, margin: Int = -1, playoff: Bool = false) -> Bool {
                ability.finalSnapKick(distance: distance, quarter: quarter, seconds: seconds, margin: margin, playoff: playoff)
            }
            // A tying or winning kick a step past the practiced line beats one throw from about 45 yards.
            for seconds in 1...4 { XCTAssertTrue(tries(seconds: seconds), kicker.name) }
            for margin in [-2, -1, 0] { XCTAssertTrue(tries(margin: margin), kicker.name) }
            XCTAssertTrue(tries(quarter: 2, margin: -20))
            XCTAssertTrue(tries(quarter: 5, margin: 0))
            // More time leaves other options, and the ordinary range still covers shorter kicks.
            XCTAssertFalse(tries(seconds: 5))
            XCTAssertFalse(tries(seconds: 0))
            XCTAssertFalse(tries(seconds: 30))
            XCTAssertFalse(tries(ability.range))
            // Three points must tie or win the game.
            XCTAssertFalse(tries(margin: -4))
            XCTAssertFalse(tries(margin: 1))
            XCTAssertFalse(tries(quarter: 3, margin: 0))
            XCTAssertFalse(tries(quarter: 5, margin: 0, playoff: true))
            // No staff asks for more than the leg can carry.
            XCTAssertFalse(tries(reach(kicker) + 1))
            XCTAssertFalse(tries(reach(kicker) + 1, quarter: 2, margin: 0))
            checked += 1
        }
        XCTAssertGreaterThan(checked, 20)
    }

    func testAnOvertimeTyingKickMustStillBeatTheChanceOfAWinningThrow() throws {
        var kicker = try XCTUnwrap(league.clubs[0].depth(at: .k).first)
        kicker.skills.power = 90
        kicker.skills.technique = 20
        let erratic = Placekicking(kicker)
        let distance = reach(kicker)
        XCTAssertLessThan(erratic.accuracy(from: distance), 0.1)
        XCTAssertFalse(erratic.finalSnapKick(distance: distance, quarter: 4, seconds: 2, margin: -3, playoff: false))
        kicker.skills.technique = 85
        let steady = Placekicking(kicker)
        XCTAssertTrue(steady.finalSnapKick(distance: distance, quarter: 4, seconds: 2, margin: -3, playoff: false))
    }

    func testFieldPlayersKickingInAnEmergencyStayWithinTheirPracticedRange() throws {
        let pool = league.clubs.flatMap(\.players).filter { $0.position != .k }
        for player in pool.prefix(400) {
            let ability = Placekicking(player)
            XCTAssertFalse(ability.finalSnapKick(distance: ability.range + 1, quarter: 4, seconds: 2, margin: -1, playoff: false))
        }
    }

    func testTheLastSnapPastThePracticedLineIsAKickOnlyWhenTheStaffWouldTryIt() throws {
        var kicks = 0, plays = 0
        for trial in 0..<128 {
            let home = league.clubs[trial % 32], away = league.clubs[(trial + 5) % 32]
            let ability = Placekicking(try AvailableRoster(home).placekicker)
            let distance = ability.range + 1 + trial % 6
            let seconds = [2, 4, 6][trial % 3]
            let deficit = [0, 1, 3, 5][trial / 3 % 4]
            var game = try FootballGame(home: home, away: away, seed: UInt64(27_000 + trial), fourthQuarterSeconds: seconds,
                                        homeDriveAt: 117 - distance, homeTimeouts: 0, homeDeficit: deficit, homeDown: 2,
                                        yardsToGo: 10)
            let play = try XCTUnwrap(game.advance())
            let kicked = play.kind == .fieldGoal || play.kind == .missedKick
            let expected = ability.finalSnapKick(distance: distance, quarter: 4, seconds: seconds, margin: -deficit, playoff: false)
            XCTAssertEqual(kicked, expected, "\(distance) yards, \(seconds) seconds, down \(deficit)")
            if kicked { kicks += 1 } else { plays += 1 }
        }
        XCTAssertGreaterThan(kicks, 20)
        XCTAssertGreaterThan(plays, 20)
    }

    func testATiedOffenseSavesItsLastTimeoutOnlyForAKickItWouldTry() throws {
        let kicker = try XCTUnwrap(league.clubs.compactMap { $0.depth(at: .k).first }.first { reach($0) > Placekicking($0).range + 2 })
        let ability = Placekicking(kicker)
        func stop(_ distance: Int, quarter: Int = 4, margin: Int = 0, playoff: Bool = false) -> Int? {
            FootballGame.finalKickTimeout(quarter: quarter, playoff: playoff, margin: margin, timeouts: 1, atWhistle: 25,
                                          distance: distance, range: ability.range, kicker: ability)
        }
        XCTAssertEqual(stop(ability.range), 3)
        XCTAssertEqual(stop(ability.range + 2), 3)
        XCTAssertEqual(stop(ability.range + 2, quarter: 5, margin: -3), 3)
        XCTAssertNil(stop(reach(kicker) + 1))
        XCTAssertNil(stop(ability.range + 2, quarter: 5, playoff: true))
        XCTAssertNil(FootballGame.finalKickTimeout(quarter: 4, playoff: false, margin: 0, timeouts: 1, atWhistle: 25,
                                                   distance: ability.range + 2, range: ability.range))
    }
}
