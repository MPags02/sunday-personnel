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
        let examples = [130, 175, 192, 257, 360, 560, 1_628, 2_817, 5_502]
        for number in examples + Array(0..<640) {
            let home = number % 32, away = (home + 1 + (number / 32) % 31) % 32
            var game = try FootballGame(home: league.clubs[home], away: league.clubs[away], seed: UInt64(870100 + number))
            let events = game.finish().events
            var score = [home: 0, away: 0], remaining = [home: 3, away: 3]
            for (play, next) in zip(events, events.dropFirst()) {
                if play.quarter == 4, play.seconds <= 45, score[home] == score[away] {
                    if play.offenseID != next.offenseID, play.kind == .interception || play.kind == .fumble {
                        sawTurnover = true
                        XCTAssertNil(play.timeoutClock)
                    }
                    if play.kind == .incompletion {
                        sawStoppedClock = true
                        XCTAssertNil(play.timeoutClock)
                    }
                }
                if let clock = play.timeoutClock {
                    XCTAssertEqual(play.timeoutTeam, play.offenseID)
                    XCTAssertEqual(play.quarter, 4)
                    XCTAssertEqual(next.quarter, 4)
                    XCTAssertEqual(score[home], score[away])
                    XCTAssertGreaterThan(remaining[play.offenseID] ?? 0, 0)
                    XCTAssertTrue([PlayKind.completion, .sack, .run, .scramble].contains(play.kind))
                    XCTAssertEqual(next.offenseID, play.offenseID)
                    XCTAssertEqual(next.spot, play.spot + play.yards)
                    XCTAssertEqual(next.seconds, clock)
                    XCTAssertTrue((1...3).contains(clock))
                    XCTAssertTrue(next.kind == .fieldGoal || next.kind == .missedKick)
                    let specialist = try XCTUnwrap(league.clubs[next.offenseID].players.first { $0.id == next.carrierID })
                    XCTAssertLessThanOrEqual(117 - next.spot, 49 + Int(specialist.skills.power / 6.5))
                    XCTAssertTrue(play.film(name: { String($0) }).chart.contains { $0.label == "Offensive timeout" })
                    made = made || next.kind == .fieldGoal
                    missed = missed || next.kind == .missedKick
                }
                if let club = play.scoringTeam { score[club, default: 0] += play.points }
                if play.quarter >= 3, let club = play.timeoutTeam { remaining[club, default: 3] -= 1 }
            }
            if made && missed && sawTurnover && sawStoppedClock { break }
        }
        XCTAssertTrue(made && missed)
        XCTAssertTrue(sawTurnover && sawStoppedClock)
    }
}
