import XCTest
@testable import PersonnelCore

/// #404 and #406: a hurrying offense saves its timeouts until the clock can't cover the drive, and an offense
/// deep in its own end with the half nearly over takes a knee. #405: a defense stops the clock before the half when
/// that is what leaves it a drive.
final class TimeoutRationingTests: XCTestCase {
    func testTheOffenseSavesTimeoutsWhileTheClockStillCoversTheDrive() {
        // Plenty of time from midfield before the half: hurry, keep the timeouts.
        XCTAssertFalse(FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: 100, spot: 50, kickRange: 52, timeouts: 3))
        // The same spot with the half almost gone: stop the clock.
        XCTAssertTrue(FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: 25, spot: 50, kickRange: 52, timeouts: 3))
        // Already in range before the half, the drive plays on for the end zone with time kept for the kick.
        XCTAssertTrue(FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: 18, spot: 70, kickRange: 52, timeouts: 1))
        XCTAssertTrue(FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: 40, spot: 70, kickRange: 52, timeouts: 1))
        XCTAssertFalse(FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: 90, spot: 70, kickRange: 52, timeouts: 1))
        // Nothing to spend.
        XCTAssertFalse(FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: 10, spot: 50, kickRange: 52, timeouts: 0))
        // Down seven late, the drive needs the end zone; down three, only range, so it can wait longer.
        XCTAssertTrue(FootballGame.offenseSpendsTimeout(quarter: 4, margin: -7, atWhistle: 40, spot: 60, kickRange: 52, timeouts: 2))
        XCTAssertFalse(FootballGame.offenseSpendsTimeout(quarter: 4, margin: -3, atWhistle: 40, spot: 60, kickRange: 52, timeouts: 2))
        // More timeouts in hand cover more in-bounds snaps, so the call can come later.
        let spends = (1...3).map { FootballGame.offenseSpendsTimeout(quarter: 4, margin: -7, atWhistle: 55, spot: 40, kickRange: 52, timeouts: $0) }
        XCTAssertEqual(spends, spends.sorted { $0 && !$1 })
        // The closer the clock, the sooner it spends: monotone in time left.
        let byClock = stride(from: 110, through: 5, by: -5).map {
            FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: $0, spot: 30, kickRange: 52, timeouts: 2)
        }
        XCTAssertEqual(byClock, byClock.sorted { !$0 && $1 })
    }

    func testATrailingOffenseKeepsTwoTimeoutsWhileAFailedDriveLeavesTimeToUseThem() {
        // Down seven from its own 30 with a minute and a half left, two timeouts stay in hand for the defense.
        XCTAssertFalse(FootballGame.offenseSpendsTimeout(quarter: 4, margin: -7, atWhistle: 90, spot: 30, kickRange: 52, timeouts: 2))
        // With a third in hand it can spend that one, and in the last minute the reserve is no longer needed.
        XCTAssertTrue(FootballGame.offenseSpendsTimeout(quarter: 4, margin: -7, atWhistle: 90, spot: 30, kickRange: 52, timeouts: 3))
        XCTAssertTrue(FootballGame.offenseSpendsTimeout(quarter: 4, margin: -7, atWhistle: 50, spot: 30, kickRange: 52, timeouts: 2))
        // Before the half there is nothing to save them for.
        XCTAssertTrue(FootballGame.offenseSpendsTimeout(quarter: 2, margin: 0, atWhistle: 90, spot: 20, kickRange: 52, timeouts: 2))
    }

    func testAStoppedClockLeavesTheDefenseMoreTimeAfterTheKick() {
        for down in 2...4 {
            let stopped = FootballGame.secondsAtChange(atWhistle: 80, down: down, runoff: 0)
            let running = FootballGame.secondsAtChange(atWhistle: 80, down: down, runoff: 20)
            XCTAssertGreaterThan(stopped, running)
            if down < 4 {
                XCTAssertLessThan(stopped, FootballGame.secondsAtChange(atWhistle: 80, down: down + 1, runoff: 0))
            }
        }
    }

    func testAnOffenseDeepInItsOwnEndKneelsOutTheHalf() {
        XCTAssertTrue(FootballGame.runsOutHalf(seconds: 15, spot: 25))
        XCTAssertTrue(FootballGame.runsOutHalf(seconds: 28, spot: 12))
        XCTAssertFalse(FootballGame.runsOutHalf(seconds: 15, spot: 45))
        XCTAssertFalse(FootballGame.runsOutHalf(seconds: 45, spot: 10))
        // A kneel this deep risks a safety, as the fourth-quarter kneel already knows.
        XCTAssertFalse(FootballGame.runsOutHalf(seconds: 5, spot: 2))
    }

    func testPlayedGamesRationTimeoutsAndKneelOnlyDeepBeforeHalftime() throws {
        let clubs = Career(seed: 64511).clubs
        var inBounds = 0, spent = 0, kneels = 0, defenseStops = 0
        for fixture in 0..<160 {
            let home = fixture % 32, away = (home + 1 + fixture / 32 % 31) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 64511_000 &+ UInt64(fixture))
            let book = game.finish()
            for (index, play) in book.events.enumerated() where play.quarter == 2 {
                if play.kind == .kneel {
                    kneels += 1
                    XCTAssertTrue(FootballGame.runsOutHalf(seconds: play.seconds, spot: play.spot))
                    XCTAssertNotEqual(play.timeoutTeam, play.offenseID, "an offense that kneels does not stop the clock")
                }
                if let caller = play.timeoutTeam, caller != play.offenseID, play.seconds <= 120 {
                    // A defense buys its drive only after a snap that kept the offense on the field short of a first down.
                    defenseStops += 1
                    let next = try XCTUnwrap(book.events.indices.contains(index + 1) ? book.events[index + 1] : nil)
                    XCTAssertEqual(next.offenseID, play.offenseID)
                    XCTAssertGreaterThanOrEqual(next.down, 2)
                    XCTAssertTrue([.run, .scramble, .sack, .completion].contains(play.kind))
                }
                guard play.seconds <= 110, [.run, .completion].contains(play.kind), play.ranOutOfBounds != true, play.points == 0,
                      book.events.indices.contains(index + 1), book.events[index + 1].offenseID == play.offenseID else { continue }
                inBounds += 1
                if play.timeoutTeam == play.offenseID { spent += 1 }
            }
        }
        XCTAssertGreaterThan(kneels, 0)
        // NFL defenses call about one timeout a game in the last two minutes of the half; the engine's used to call almost none.
        XCTAssertGreaterThan(defenseStops, 160 / 3)
        XCTAssertGreaterThan(inBounds, 200)
        // The offense used to stop the clock after nearly every in-bounds snap until it had none (NFL about 18%).
        XCTAssertGreaterThan(spent, 0)
        XCTAssertLessThan(Double(spent) / Double(inBounds), 0.45)
    }
}
