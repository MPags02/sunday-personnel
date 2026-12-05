import XCTest
@testable import PersonnelCore

final class LateClockTimeoutTests: XCTestCase {
    func testTheTrailingDefenseStartsStoppingTheClockEarlierWhenItNeedsMoreScores() {
        func chance(_ seconds: Int, _ margin: Int) -> Double {
            FootballGame.clockStopChance(quarter: 4, atWhistle: seconds, margin: margin)
        }
        XCTAssertGreaterThan(chance(200, 7), chance(330, 7))
        XCTAssertGreaterThan(chance(300, 14), chance(300, 7))
        XCTAssertLessThan(chance(400, 7), 0.05)
        XCTAssertEqual(chance(200, 17), 0)
        XCTAssertEqual(chance(200, 0), 0)
        XCTAssertEqual(FootballGame.clockStopChance(quarter: 3, atWhistle: 200, margin: 7), 0)
    }

    func testADefenseDownOneScoreSpendsTimeoutsBeforeTheTwoMinuteWarning() throws {
        let clubs = Career(seed: 64511).clubs
        func earlyStops(lead: Int) throws -> (stops: Int, games: Int) {
            var stops = 0
            for i in 0..<30 {
                var game = try FootballGame(home: clubs[0], away: clubs[1], seed: UInt64(4120 + i),
                    fourthQuarterSeconds: 270, homeDriveAt: 30, homeTimeouts: 3, homeLead: lead)
                let record = game.finish()
                stops += record.events.filter {
                    $0.offenseID == clubs[0].id && $0.quarter == 4 && $0.seconds > 125 && $0.timeoutTeam == clubs[1].id
                }.count
            }
            return (stops, 30)
        }
        // Behind by a touchdown, the defense buys back clock on the leader's drive.
        XCTAssertGreaterThan(try earlyStops(lead: 7).stops, 10)
        // Three scores down there is nothing left to save the clock for.
        XCTAssertEqual(try earlyStops(lead: 20).stops, 0)
    }
}
