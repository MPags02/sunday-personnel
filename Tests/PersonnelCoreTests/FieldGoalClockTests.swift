import Foundation
import XCTest
@testable import PersonnelCore

final class FieldGoalClockTests: XCTestCase {
    func testOffenseCanUseOnlyTimeLeftAtTheWhistleInItsKickersRange() {
        func stop(clock: Int = 35, distance: Int = 57, range: Int = 57, timeouts: Int = 1,
                  quarter: Int = 4, margin: Int = 0) -> Int? {
            FootballGame.finalKickTimeout(quarter: quarter, margin: margin, timeouts: timeouts,
                                           atWhistle: clock, distance: distance, range: range)
        }
        XCTAssertEqual(stop(), 3)
        XCTAssertEqual(stop(clock: 1), 1)
        XCTAssertEqual(stop(clock: 2), 2)
        XCTAssertEqual(stop(clock: 40), 3)
        XCTAssertNil(stop(clock: 0))
        XCTAssertNil(stop(clock: -2))
        XCTAssertNil(stop(clock: 41))
        XCTAssertNil(stop(distance: 58))
        XCTAssertEqual(stop(distance: 58, range: 59), 3)
        XCTAssertNil(stop(timeouts: 0))
        XCTAssertNil(stop(quarter: 2))
        XCTAssertNil(stop(quarter: 5))
        XCTAssertNil(stop(margin: 3))
        XCTAssertNil(stop(margin: -3))
    }

    func testEndGameSetupPreservesPossessionAndKicksFromTheRecordedSpot() throws {
        let league = Career(seed: 8701)
        var made = false, missed = false
        var sawTurnover = false, sawStoppedClock = false
        var sawNoTimeouts = false
        for number in 0..<512 {
            let home = league.clubs[number % 32], away = league.clubs[(number + 1) % 32]
            let remaining = number.isMultiple(of: 5) ? 0 : 1
            var game = try FootballGame(home: home, away: away, seed: UInt64(870100 + number),
                                        fourthQuarterSeconds: 29, homeDriveAt: 65, homeTimeouts: remaining)
            XCTAssertEqual(game.record.homePoints, game.record.awayPoints)
            let play = try XCTUnwrap(game.advance()), next = try XCTUnwrap(game.advance())
            XCTAssertEqual(play.quarter, 4)
            XCTAssertEqual(play.seconds, 29)
            XCTAssertEqual(play.offenseID, home.id)
            if play.offenseID != next.offenseID, play.kind == .interception || play.kind == .fumble {
                sawTurnover = true
                XCTAssertNil(play.timeoutClock)
            }
            if play.kind == .incompletion {
                sawStoppedClock = true
                XCTAssertNil(play.timeoutClock)
            }
            if remaining == 0 {
                sawNoTimeouts = true
                XCTAssertNil(play.timeoutClock)
            }
            if let clock = play.timeoutClock {
                XCTAssertGreaterThan(remaining, 0)
                XCTAssertEqual(play.timeoutTeam, play.offenseID)
                XCTAssertTrue([PlayKind.completion, .sack, .run, .scramble].contains(play.kind))
                XCTAssertEqual(next.quarter, 4)
                XCTAssertEqual(next.offenseID, play.offenseID)
                XCTAssertEqual(next.spot, play.spot + play.yards)
                XCTAssertEqual(next.seconds, clock)
                XCTAssertTrue((1...3).contains(clock))
                XCTAssertLessThan(clock, play.seconds)
                XCTAssertTrue(next.kind == .fieldGoal || next.kind == .missedKick)
                let specialist = try XCTUnwrap(home.depth(at: .k).first { $0.weeksOut == 0 })
                XCTAssertEqual(next.carrierID, specialist.id)
                XCTAssertLessThanOrEqual(117 - next.spot, 49 + Int(specialist.skills.power / 6.5))
                XCTAssertTrue(play.film(name: { String($0) }).chart.contains { $0.label == "Offensive timeout" })
                made = made || next.kind == .fieldGoal
                missed = missed || next.kind == .missedKick
            }
            if made && missed && sawTurnover && sawStoppedClock && sawNoTimeouts { break }
        }
        XCTAssertTrue(made, "The offense must kick and score")
        XCTAssertTrue(missed, "The offense must also attempt a kick it misses")
        XCTAssertTrue(sawTurnover, "Losing possession cannot buy the offense a timeout")
        XCTAssertTrue(sawStoppedClock, "An incomplete pass already stops the clock")
        XCTAssertTrue(sawNoTimeouts)
    }
}
