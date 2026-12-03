import XCTest
@testable import PersonnelCore

final class SnapTempoTests: XCTestCase {
    func testCallersDifferAndTheScoreAndClockMoveEveryCaller() {
        let shares = stride(from: 0.0, through: 1.0, by: 0.05).map { SnapTempo(preference: $0).neutralShare }
        XCTAssertEqual(shares, shares.sorted())
        XCTAssertLessThan(SnapTempo(preference: 0.5).neutralShare, 0.1)
        XCTAssertGreaterThan(SnapTempo(preference: 1).neutralShare, 0.5)
        XCTAssertEqual(SnapTempo(preference: nil).neutralShare, SnapTempo(preference: 0.5).neutralShare)

        for preference in [0.0, 0.5, 0.97] {
            let tempo = SnapTempo(preference: preference)
            let neutral = tempo.noHuddleShare(quarter: 1, seconds: 600, margin: 0)
            XCTAssertEqual(tempo.noHuddleShare(quarter: 3, seconds: 600, margin: -3), neutral, accuracy: 0.02)
            // Down two scores with ten minutes left, then down one score with four minutes left.
            let chasing = tempo.noHuddleShare(quarter: 4, seconds: 600, margin: -14)
            XCTAssertGreaterThan(chasing, neutral + 0.1)
            XCTAssertGreaterThan(tempo.noHuddleShare(quarter: 4, seconds: 240, margin: -14), chasing)
            XCTAssertGreaterThan(tempo.noHuddleShare(quarter: 4, seconds: 240, margin: -4), neutral)
            // A lead late in the game slows any caller down.
            XCTAssertLessThan(tempo.noHuddleShare(quarter: 4, seconds: 500, margin: 10), neutral * 0.5 + 1e-9)
            XCTAssertLessThanOrEqual(tempo.noHuddleShare(quarter: 4, seconds: 240, margin: -30), 0.71 + neutral)
        }
    }

    func testANoHuddleSnapComesSoonerAndALongGainTakesAWalk() {
        for draw in stride(from: 0.0, to: 1.0, by: 0.1) {
            let huddle = SnapTempo.secondsToSnap(noHuddle: false, draw: draw, yards: 4, sack: false, quarter: 1, margin: 0)
            let fast = SnapTempo.secondsToSnap(noHuddle: true, draw: draw, yards: 4, sack: false, quarter: 1, margin: 0)
            XCTAssertGreaterThanOrEqual(huddle - fast, 7)
            XCTAssertLessThanOrEqual(huddle, 40)
            XCTAssertGreaterThan(SnapTempo.secondsToSnap(noHuddle: true, draw: draw, yards: 40, sack: false, quarter: 1, margin: 0), fast)
            XCTAssertGreaterThan(SnapTempo.secondsToSnap(noHuddle: false, draw: draw, yards: 45, sack: false, quarter: 1, margin: 0), huddle)
            XCTAssertGreaterThan(SnapTempo.secondsToSnap(noHuddle: false, draw: draw, yards: 4, sack: false, quarter: 4, margin: 10), huddle)
        }
    }

    func testAnUpTempoCallerRunsMorePlaysInTheSameGames() throws {
        let clubs = Career(seed: 29_401).clubs
        var plays = [0, 0], seconds = [0, 0], snaps = [0, 0]
        for (index, preference) in [0.02, 0.995].enumerated() {
            for game in 0..<40 {
                var home = clubs[game % 8], away = clubs[8 + game % 8]
                home.plan.tempoPreference = preference
                away.plan.tempoPreference = 0.5
                var match = try FootballGame(home: home, away: away, seed: UInt64(7_000 + game))
                let record = match.finish()
                let offense = record.events.filter { $0.offenseID == home.id }
                plays[index] += offense.filter { [.run, .completion, .incompletion, .sack, .scramble, .interception].contains($0.kind) }.count
                for (a, b) in zip(record.events, record.events.dropFirst()) where a.offenseID == home.id && b.offenseID == home.id
                    && a.quarter == b.quarter && a.quarter <= 3 && a.seconds > 160 && [.run, .completion].contains(a.kind)
                    && a.ranOutOfBounds != true && a.timeoutTeam == nil && a.points == 0 && a.injuredID == nil {
                    seconds[index] += a.seconds - b.seconds
                    snaps[index] += 1
                }
            }
        }
        let slow = Double(seconds[0]) / Double(snaps[0]), fast = Double(seconds[1]) / Double(snaps[1])
        XCTAssertGreaterThan(slow - fast, 4, "slow \(slow) fast \(fast)")
        XCTAssertGreaterThan(plays[1], plays[0])
    }
}
