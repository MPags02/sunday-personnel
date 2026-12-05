import XCTest
@testable import PersonnelCore

final class HomeCrowdTests: XCTestCase {
    /// Only the visiting offense hears the crowd, and only when a crowd fills the stadium.
    func testOnlyAVisitingPassSetTrailsTheSnapBeforeACrowd() throws {
        let clubs = Career(seed: 64_517).clubs
        for crowd in [true, false] {
            var home = 0, away = 0
            for fixture in 0..<6 {
                let host = fixture * 5 % 32, guest = (host + 9) % 32
                var game = try FootballGame(home: clubs[host], away: clubs[guest], seed: 41_000 + UInt64(fixture))
                game.homeCrowd = crowd
                nonisolated(unsafe) var calls: [(Int, PassMatchup)] = []
                game.observePass = { offense, _, matchup, _ in calls.append((offense, matchup)) }
                _ = game.finish()
                for (offense, matchup) in calls {
                    if offense == clubs[host].id || !crowd {
                        XCTAssertEqual(matchup.crowdVolume, 0)
                        XCTAssertEqual(matchup.snapDelay, 0)
                        home += 1
                    } else {
                        XCTAssertTrue([0.5, 1].contains(matchup.crowdVolume))
                        XCTAssertEqual(matchup.snapDelay, CrowdNoise.silentCountDelay * matchup.crowdVolume)
                        away += 1
                    }
                }
            }
            XCTAssertGreaterThan(home, 0)
            if crowd { XCTAssertGreaterThan(away, 0) } else { XCTAssertEqual(away, 0) }
        }
    }

    func testTheCrowdQuietsOnlyOnceALateGameIsOutOfReach() {
        XCTAssertEqual(CrowdNoise.volume(quarter: 2, homeLead: -24), 1)
        XCTAssertEqual(CrowdNoise.volume(quarter: 4, homeLead: 14), 1)
        XCTAssertEqual(CrowdNoise.volume(quarter: 4, homeLead: 17), 0.5)
        XCTAssertEqual(CrowdNoise.volume(quarter: 4, homeLead: -21), 0.5)
    }

    /// Aware readers lose less to the noise, and nobody loses anything without a crowd.
    func testAwareReadersLoseLessSeparationToTheNoise() {
        let clubs = Career(seed: 64_517).clubs
        let players = clubs.flatMap(\.players).filter { [.qb, .wr].contains($0.position) }
        let sharp = players.max { $0.skills.awareness < $1.skills.awareness }!
        let raw = players.min { $0.skills.awareness < $1.skills.awareness }!
        XCTAssertLessThan(CrowdNoise.readLoss(volume: 1, passer: sharp, receiver: sharp),
                          CrowdNoise.readLoss(volume: 1, passer: raw, receiver: raw))
        XCTAssertEqual(CrowdNoise.readLoss(volume: 0, passer: raw, receiver: raw), 0)
    }

    /// The same visiting dropbacks, replayed with and without the crowd: more pressure and fewer open receivers.
    func testACrowdBringsTheRushSoonerAndClosesWindows() throws {
        let clubs = Career(seed: 64_519).clubs
        var road = 0, quiet = 0, roadOpen = 0, quietOpen = 0, passes = 0
        for fixture in 0..<16 {
            let host = fixture * 3 % 32, guest = (host + 11) % 32
            var game = try FootballGame(home: clubs[host], away: clubs[guest], seed: 52_000 + UInt64(fixture))
            game.homeCrowd = true
            nonisolated(unsafe) var calls: [(PassMatchup, UInt64)] = []
            game.observePass = { offense, _, matchup, seed in
                if offense == clubs[guest].id { calls.append((matchup, seed)) }
            }
            _ = game.finish()
            for (matchup, seed) in calls {
                var silent = matchup
                silent.snapDelay = 0
                silent.crowdVolume = 0
                passes += 1
                let loud = Passing.resolve(matchup, seed: seed), calm = Passing.resolve(silent, seed: seed)
                if loud.pressured { road += 1 }
                if calm.pressured { quiet += 1 }
                if loud.separated { roadOpen += 1 }
                if calm.separated { quietOpen += 1 }
            }
        }
        XCTAssertGreaterThan(passes, 300)
        XCTAssertGreaterThan(road, quiet)
        XCTAssertLessThan(roadOpen, quietOpen)
    }
}
