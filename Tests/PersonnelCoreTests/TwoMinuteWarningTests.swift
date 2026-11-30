import XCTest
@testable import PersonnelCore

final class TwoMinuteWarningTests: XCTestCase {
    func testClockStopsBetweenSnapsAndLetsAPlayAcrossTwoMinutesFinish() {
        func warning(_ quarter: Int, _ playoff: Bool, _ before: Int, _ whistle: Int, _ next: Int) -> Int? {
            FootballGame.twoMinuteWarning(quarter: quarter, playoff: playoff, before: before, atWhistle: whistle, nextSnap: next)
        }
        XCTAssertEqual(warning(2, false, 145, 138, 103), 120)
        XCTAssertEqual(warning(4, false, 122, 115, 79), 115)
        XCTAssertEqual(warning(4, false, 125, 120, 120), 120)
        XCTAssertNil(warning(2, false, 120, 115, 78))
        XCTAssertNil(warning(4, false, 145, 138, 128))
        XCTAssertNil(warning(1, false, 122, 115, 79))
        XCTAssertNil(warning(3, false, 122, 115, 79))
        XCTAssertEqual(warning(5, false, 122, 115, 115), 115)
        XCTAssertNil(warning(5, true, 122, 115, 115))
        XCTAssertEqual(warning(6, true, 122, 115, 115), 115)
        XCTAssertNil(warning(7, true, 122, 115, 115))
        XCTAssertEqual(warning(8, true, 122, 115, 115), 115)
    }

    func testEachHalfRecordsOneOfficialStoppageWithoutChargingATeamOrAddingASnap() throws {
        let clubs = Career(seed: 64511).clubs
        var sawBetween = false, sawLive = false
        for seed in 1...16 {
            var sim = try FootballGame(home: clubs[0], away: clubs[1], seed: UInt64(seed))
            let game = sim.finish()
            for quarter in [2, 4] {
                let stops = game.events.filter { $0.quarter == quarter && $0.twoMinuteWarningClock != nil }
                XCTAssertEqual(stops.count, 1)
                let play = try XCTUnwrap(stops.first)
                let next = game.events[play.id + 1]
                let clock = try XCTUnwrap(play.twoMinuteWarningClock)
                XCTAssertEqual(next.quarter, quarter)
                XCTAssertEqual(next.seconds, clock)
                XCTAssertGreaterThan(play.seconds, 120)
                XCTAssertNil(play.timeoutTeam)
                XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "Two-minute warning" })
                sawBetween = sawBetween || clock == 120
                sawLive = sawLive || clock < 120
                let stored = try PropertyListEncoder().encode(play)
                XCTAssertEqual(try PropertyListDecoder().decode(PlayEvent.self, from: stored).twoMinuteWarningClock, clock)
            }
            XCTAssertFalse(game.events.contains { [1, 3].contains($0.quarter) && $0.twoMinuteWarningClock != nil })
        }
        XCTAssertTrue(sawBetween)
        XCTAssertTrue(sawLive)
    }
}
