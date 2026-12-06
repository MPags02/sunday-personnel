import XCTest
@testable import PersonnelCore

/// Tied late, a defense facing a go-ahead kick stops the clock after each early-down stop once its timeouts
/// can cover every remaining down. A conversion or too few timeouts leaves the clock to the offense.
final class DefensiveDownTimeoutTests: XCTestCase {
    private struct Snap { let play: PlayEvent; let next: PlayEvent }

    /// Plays one snap from a tied fourth-quarter series and returns it with the snap that followed.
    private func snap(trial: Int, down: Int, defensiveTimeouts: Int, seconds: Int = 50, spot: Int = 70) throws -> Snap? {
        let clubs = Career(seed: 69503).clubs
        var game = try FootballGame(home: clubs[1], away: clubs[2], seed: UInt64(67_000 + trial),
                                    fourthQuarterSeconds: seconds, homeDriveAt: spot, homeTimeouts: 3,
                                    homeDown: down, yardsToGo: 10, awayTimeouts: defensiveTimeouts)
        guard let play = game.advance(), let next = game.advance() else { return nil }
        return Snap(play: play, next: next)
    }

    /// A live down that ended in bounds, short of the line to gain or past it, with the offense still in kick range
    /// and nothing else stopping the clock.
    private func inboundsStop(_ snap: Snap) throws -> Bool {
        let play = snap.play, home = Career(seed: 69503).clubs[1]
        let range = Placekicking(try AvailableRoster(home).placekicker).range
        return [.run, .scramble, .completion, .sack].contains(play.kind) && play.ranOutOfBounds != true
            && play.contactFumble == nil && play.injuredID == nil && play.points == 0
            && snap.next.offenseID == play.offenseID && 117 - snap.next.spot <= range
    }

    private func checkStops(down: Int, defensiveTimeouts: Int, expectDefense: Bool) throws {
        let away = Career(seed: 69503).clubs[2].id
        var stops = 0, conversions = 0
        for trial in 0..<160 {
            guard let snap = try snap(trial: trial, down: down, defensiveTimeouts: defensiveTimeouts) else { continue }
            let play = snap.play
            guard try inboundsStop(snap) else { continue }
            if snap.next.down == 1 {
                // A conversion means the defense can no longer stop every remaining down.
                conversions += 1
                XCTAssertNotEqual(play.timeoutTeam, away, "trial \(trial)")
                continue
            }
            XCTAssertEqual(snap.next.down, down + 1)
            stops += 1
            if expectDefense {
                XCTAssertEqual(play.timeoutTeam, away, "trial \(trial)")
                let whistle = try XCTUnwrap(play.receivingTimeoutAt, "trial \(trial)")
                XCTAssertEqual(snap.next.seconds, whistle, "trial \(trial)")
                XCTAssertNil(play.timeoutClock)
            } else {
                XCTAssertNotEqual(play.timeoutTeam, away, "trial \(trial)")
                XCTAssertNil(play.receivingTimeoutAt)
            }
            if stops >= 8 && conversions >= 2 { break }
        }
        XCTAssertGreaterThanOrEqual(stops, 8)
    }

    func testDefenseStopsTheClockAfterAnEarlyDownStopWhenItsTimeoutsCoverEveryDown() throws {
        // After first down three stops remain, after second down two.
        try checkStops(down: 1, defensiveTimeouts: 3, expectDefense: true)
        try checkStops(down: 2, defensiveTimeouts: 2, expectDefense: true)
    }

    func testDefenseWaitsWhenItCannotStopEveryRemainingDown() throws {
        try checkStops(down: 1, defensiveTimeouts: 2, expectDefense: false)
        try checkStops(down: 2, defensiveTimeouts: 1, expectDefense: false)
    }

    func testDefenseKeepsItsTimeoutsWhenTheOffenseCannotRunOutTheClock() throws {
        let away = Career(seed: 69503).clubs[2].id
        var stops = 0
        for trial in 0..<80 {
            // From second down the offense can drain about 100 seconds before its kick, far less than this.
            guard let snap = try snap(trial: trial, down: 2, defensiveTimeouts: 3, seconds: 115, spot: 70) else { continue }
            guard try inboundsStop(snap), snap.next.down == 3 else { continue }
            stops += 1
            XCTAssertNotEqual(snap.play.timeoutTeam, away, "trial \(trial)")
            if stops >= 6 { break }
        }
        XCTAssertGreaterThanOrEqual(stops, 6)
    }

    func testAStoppedSeriesEndsInTheKickWithTimeForAReply() throws {
        let clubs = Career(seed: 69503).clubs
        let home = clubs[1], away = clubs[2]
        var series = 0
        // Three straight in-bounds stops are uncommon across the additional formations.
        for trial in 0..<800 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(67_500 + trial),
                                        fourthQuarterSeconds: 45, homeDriveAt: 70, homeTimeouts: 3,
                                        homeDown: 1, yardsToGo: 10, awayTimeouts: 3)
            var plays: [PlayEvent] = []
            while let play = game.advance(), play.offenseID == home.id, plays.count < 6 {
                plays.append(play)
                if [.fieldGoal, .missedKick].contains(play.kind) { break }
            }
            guard plays.count == 4, plays.map(\.down) == [1, 2, 3, 4],
                  [.fieldGoal, .missedKick].contains(plays[3].kind), plays[3].toGo >= 3,
                  plays.prefix(3).allSatisfy({ $0.ranOutOfBounds != true && $0.kind != .incompletion && $0.injuredID == nil })
            else { continue }
            series += 1
            for play in plays.prefix(3) {
                XCTAssertEqual(play.timeoutTeam, away.id, "trial \(trial) down \(play.down)")
            }
            // Three timeouts leave the defense its reply after the kick instead of a final-second snap.
            XCTAssertGreaterThan(plays[3].seconds, 10, "trial \(trial)")
            if series >= 3 { break }
        }
        XCTAssertGreaterThanOrEqual(series, 3)
    }

    func testTimeoutsMustCoverThisWhistleAndEveryDownBeforeTheKick() {
        XCTAssertTrue(FootballGame.downsBeforeKickCovered(down: 2, timeouts: 3, atWhistle: 90))
        XCTAssertFalse(FootballGame.downsBeforeKickCovered(down: 2, timeouts: 2, atWhistle: 90))
        XCTAssertTrue(FootballGame.downsBeforeKickCovered(down: 3, timeouts: 2, atWhistle: 40))
        XCTAssertFalse(FootballGame.downsBeforeKickCovered(down: 3, timeouts: 1, atWhistle: 40))
        XCTAssertTrue(FootballGame.downsBeforeKickCovered(down: 4, timeouts: 1, atWhistle: 60))
        XCTAssertFalse(FootballGame.downsBeforeKickCovered(down: 4, timeouts: 3, atWhistle: 61))
        // A fresh set of downs is more than three timeouts can cover.
        XCTAssertFalse(FootballGame.downsBeforeKickCovered(down: 1, timeouts: 3, atWhistle: 40))
        // Nearly out of time, or before the offense could run the clock out, there is nothing to buy.
        XCTAssertFalse(FootballGame.downsBeforeKickCovered(down: 3, timeouts: 3, atWhistle: 4))
        XCTAssertFalse(FootballGame.downsBeforeKickCovered(down: 3, timeouts: 3, atWhistle: 101))
        XCTAssertFalse(FootballGame.downsBeforeKickCovered(down: 2, timeouts: 3, atWhistle: 121))
    }
}
