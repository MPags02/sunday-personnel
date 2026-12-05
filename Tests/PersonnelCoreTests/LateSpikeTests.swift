import XCTest
@testable import PersonnelCore

final class LateSpikeTests: XCTestCase {
    func testSpikesSaveAnotherUsefulSnap() {
        func spike(quarter: Int = 4, seconds: Int = 15, deficit: Int = 7, down: Int = 2, spot: Int = 65,
                   timeouts: Int = 0, kick: Bool = false, reliableKick: Bool = false) -> Bool {
            FootballGame.shouldSpike(quarter: quarter, seconds: seconds, margin: -deficit, down: down,
                                     spot: spot, timeouts: timeouts, settingUpKick: kick, reliableKick: reliableKick)
        }
        XCTAssertTrue(spike(quarter: 2, seconds: 10, kick: true))
        XCTAssertFalse(spike(quarter: 2, seconds: 11, kick: true))
        XCTAssertFalse(spike(quarter: 2, seconds: 10))
        XCTAssertTrue(spike(deficit: 2, kick: true))
        XCTAssertTrue(spike(seconds: 20, deficit: 0, kick: true, reliableKick: true))
        XCTAssertTrue(spike(deficit: 14))
        XCTAssertTrue(spike(deficit: 2, spot: 55))
        XCTAssertTrue(spike(seconds: 28, spot: 50))
        XCTAssertFalse(spike(seconds: 29))
        XCTAssertTrue(spike(seconds: 15, down: 3, spot: 55))
        XCTAssertFalse(spike(seconds: 16, down: 3))
        XCTAssertFalse(spike(seconds: 15, down: 3, spot: 54))
        XCTAssertFalse(spike(seconds: 1))
        XCTAssertFalse(spike(down: 4))
        XCTAssertFalse(spike(timeouts: 1))
        XCTAssertFalse(spike(spot: 49))
        XCTAssertFalse(spike(deficit: -1))
        XCTAssertFalse(spike(quarter: 5))
    }

    func testTouchdownDriveSpikesThenUsesTheSavedDownAtTheSameSpot() throws {
        let clubs = Career(seed: 64_512).clubs
        for deficit in [7, 10] {
            var witnessed = 0
            for trial in 0..<100 {
                let home = clubs[trial % clubs.count], away = clubs[(trial + 1) % clubs.count]
                var game = try FootballGame(home: home, away: away, seed: UInt64(41_600 + trial),
                                            fourthQuarterSeconds: 29, homeDriveAt: 72, homeTimeouts: 0,
                                            homeDeficit: deficit)
                var previous: PlayEvent?
                while let play = game.advance(), play.quarter == 4, play.offenseID == home.id {
                    defer { previous = play }
                    guard play.spike == true else { continue }
                    XCTAssertEqual(play.offensiveUnit, previous?.offensiveUnit)
                    XCTAssertEqual(play.defensiveUnit, previous?.defensiveUnit)
                    XCTAssertNil(play.targetID)
                    XCTAssertEqual(play.kind, .incompletion)
                    let next = try XCTUnwrap(game.advance())
                    XCTAssertEqual(next.offenseID, home.id)
                    XCTAssertEqual(next.spot, play.spot)
                    XCTAssertEqual(next.down, play.down + 1)
                    XCTAssertEqual(next.seconds, play.seconds - 1)
                    XCTAssertFalse([.fieldGoal, .missedKick, .punt].contains(next.kind))
                    witnessed += 1
                    break
                }
                if witnessed == 3 { break }
            }
            XCTAssertEqual(witnessed, 3, "Deficit of \(deficit) must produce a touchdown-drive spike")
        }
    }
}
