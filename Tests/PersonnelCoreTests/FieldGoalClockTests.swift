import Foundation
import XCTest
@testable import PersonnelCore

final class FieldGoalClockTests: XCTestCase {
    func testOrdinaryTimeoutNeedsTimeLeftAtTheWhistle() throws {
        // From his own 40 a drive four points down still needs every second, so it stops the clock when it can;
        // deeper in his own end before the half he would take a knee instead (#406).
        let league = Career(seed: 72431)
        let home = league.clubs[12], away = league.clubs[23]
        for quarter in [2, 4] {
            for seconds in [3, 20] {
                var observed = 0
                for seed in 0..<48 {
                    var game = try FootballGame(home: home, away: away, seed: UInt64(seed),
                                                regulationQuarter: quarter, seconds: seconds, homeDriveAt: 40,
                                                homeTimeouts: 1, homeDeficit: 4)
                    let play = try XCTUnwrap(game.advance())
                    guard [.run, .scramble, .completion, .sack].contains(play.kind),
                          play.ranOutOfBounds != true, play.points == 0, play.injuredID == nil else { continue }
                    observed += 1
                    if seconds == 3 {
                        XCTAssertNil(play.timeoutTeam)
                    } else {
                        XCTAssertEqual(play.timeoutTeam, home.id)
                    }
                }
                XCTAssertGreaterThan(observed, 0)
            }
        }
    }

    func testStaffCanTakeThreeFirstAndStillLeaveTimeForAnotherPossession() throws {
        let club = Career(seed: 8701).clubs[0]
        var coach = club.plan, kicker = try XCTUnwrap(club.depth(at: .k).first)
        coach.aggression = 0.5
        kicker.skills.technique = 65
        kicker.skills.power = 85
        func call(_ time: Int, _ margin: Int, _ down: Int, _ toGo: Int, _ spot: Int,
                  timeouts: Int = 0, quarter: Int = 4, draw: Double = 0.5) -> Bool? {
            coach.kickBeforeLastPossession(quarter: quarter, seconds: time, margin: margin, down: down,
                toGo: toGo, spot: spot, timeouts: timeouts, kicker: kicker, draw: draw)
        }
        XCTAssertEqual(call(40, -10, 2, 10, 75), true)
        XCTAssertEqual(call(40, -10, 2, 10, 75, timeouts: 3), false)
        XCTAssertEqual(call(95, -11, 4, 8, 75), true)
        XCTAssertEqual(call(95, -9, 4, 1, 98, draw: 0.1), false)
        // An early kick pays while a deep kickoff still leaves time now but would not a few snaps later.
        XCTAssertEqual(call(150, -10, 3, 13, 73, timeouts: 2, draw: 0.05), true)
        XCTAssertEqual(call(150, -10, 3, 13, 73, timeouts: 2, draw: 0.95), false)
        XCTAssertEqual(call(98, -10, 3, 13, 73, timeouts: 2, draw: 0.05), false)
        XCTAssertNil(call(2, -10, 3, 7, 67))
        XCTAssertNil(call(30, -14, 4, 6, 80))
        XCTAssertNil(call(30, -7, 4, 6, 80))
        XCTAssertNil(call(45, -10, 4, 6, 80, quarter: 5))
        XCTAssertEqual(call(18, -9, 2, 6, 61), true)
        kicker.skills.power = 38
        XCTAssertNil(call(18, -9, 2, 6, 61))
        XCTAssertEqual(call(145, -10, 4, 7, 51), false)
        XCTAssertNil(call(145, -10, 4, 7, 18))
    }

    func testLateFourthDownCanStillUseTwoFieldGoalsWhenThereIsTimeForAStop() {
        var staff = Career(seed: 64517).clubs[0].plan
        staff.aggression = 0.5
        func needsTD(_ deficit: Int, _ seconds: Int, _ yards: Int, _ timeouts: Int, down: Int = 4, quarter: Int = 4) -> Bool {
            staff.needsTouchdownOnThisDrive(quarter: quarter, seconds: seconds, margin: -deficit,
                                            down: down, toGo: yards, timeouts: timeouts)
        }
        XCTAssertTrue(needsTD(5, 82, 4, 2))
        XCTAssertTrue(needsTD(7, 114, 20, 3))
        XCTAssertFalse(needsTD(4, 82, 20, 3))
        XCTAssertTrue(needsTD(4, 82, 20, 0))
        XCTAssertTrue(needsTD(4, 60, 20, 3))
        XCTAssertTrue(needsTD(4, 110, 20, 3, down: 3))
        XCTAssertTrue(needsTD(4, 82, 20, 3, quarter: 5))
        XCTAssertFalse(needsTD(3, 82, 4, 2))
        XCTAssertFalse(needsTD(9, 82, 4, 2))
        XCTAssertFalse(needsTD(5, 121, 4, 2))
        XCTAssertFalse(needsTD(5, 82, 4, 2, quarter: 2))
    }

    func testSpikeKeepsTheKickAndCountsAsAnUntargetedPassAttempt() throws {
        let league = Career(seed: 64512)
        var witnessed = 0, repeatedAfterFlag = 0
        for trial in 0..<2_048 where witnessed < 8 || repeatedAfterFlag == 0 {
            let home = league.clubs[trial % 32], away = league.clubs[(trial + 1) % 32]
            let range = Placekicking(try AvailableRoster(home).placekicker).range
            let deficit = trial % 3 + 1
            var game = try FootballGame(home: home, away: away, seed: UInt64(41600 + trial),
                                        fourthQuarterSeconds: 29, homeDriveAt: 75, homeTimeouts: 0,
                                        homeDeficit: deficit)
            for _ in 0..<8 {
                let previous = game.record.events.last
                let oldLines = game.record.players
                guard let play = game.advance() else { break }
                // The out-of-range spike follows the touchdown path, covered by LateSpikeTests.
                guard play.spike == true, play.offenseID == home.id, 117 - play.spot <= range else { continue }
                witnessed += 1
                let prior = try XCTUnwrap(previous), qb = try XCTUnwrap(play.passerID)
                XCTAssertNil(prior.timeoutTeam)
                XCTAssertTrue([.run, .completion, .scramble, .sack].contains(prior.kind))
                XCTAssertEqual(play.offensiveUnit, prior.offensiveUnit)
                XCTAssertEqual(play.defensiveUnit, prior.defensiveUnit)
                XCTAssertEqual(play.kind, .incompletion)
                XCTAssertNil(play.targetID)
                XCTAssertNil(play.pass)
                let line = try XCTUnwrap(game.record.players[qb])
                XCTAssertEqual(line.attempts, (oldLines[qb]?.attempts ?? 0) + 1)
                XCTAssertEqual(line.spikes, (oldLines[qb]?.spikes ?? 0) + 1)
                XCTAssertEqual(line.completions, oldLines[qb]?.completions ?? 0)
                var total = PlayerLine()
                total.add(line)
                XCTAssertEqual(total.spikes, line.spikes)
                let restored = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play))
                XCTAssertEqual(restored.film(name: String.init).result, "Spike · clock stopped")
                var attempt = try XCTUnwrap(game.advance())
                XCTAssertEqual(attempt.down, play.down + 1)
                XCTAssertEqual(attempt.spot, play.spot)
                XCTAssertEqual(attempt.seconds, play.seconds - 1)
                while let flag = attempt.kickSnapFoul {
                    XCTAssertEqual(flag.previousSpot, attempt.spot)
                    XCTAssertEqual(attempt.points, 0)
                    XCTAssertEqual(attempt.yards, flag.enforcedSpot - flag.previousSpot)
                    let retry = try XCTUnwrap(game.advance())
                    XCTAssertEqual(retry.offenseID, attempt.offenseID)
                    XCTAssertEqual(retry.spot, flag.enforcedSpot)
                    XCTAssertEqual(retry.down, attempt.firstDown ? 1 : attempt.down)
                    XCTAssertEqual(retry.seconds, attempt.seconds)
                    repeatedAfterFlag += 1
                    attempt = retry
                }
                if 117 - attempt.spot <= range {
                    XCTAssertTrue([.fieldGoal, .missedKick].contains(attempt.kind),
                        "Trial \(trial), spot \(attempt.spot), \(attempt.seconds) seconds, range \(range), play \(attempt.kind)")
                }
                break
            }
        }
        XCTAssertGreaterThan(witnessed, 1)
        XCTAssertGreaterThan(repeatedAfterFlag, 0)
    }

    func testOffenseCanUseOnlyTimeLeftAtTheWhistleInItsKickersRange() {
        func stop(clock: Int = 35, distance: Int = 57, range: Int = 57, timeouts: Int = 1,
                  quarter: Int = 4, margin: Int = 0, playoff: Bool = false) -> Int? {
            FootballGame.finalKickTimeout(quarter: quarter, playoff: playoff, margin: margin, timeouts: timeouts,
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
        XCTAssertEqual(stop(quarter: 5), 3)
        XCTAssertEqual(stop(quarter: 5, margin: -3), 3)
        XCTAssertNil(stop(quarter: 5, margin: -4))
        XCTAssertNil(stop(quarter: 5, margin: 3))
        XCTAssertNil(stop(quarter: 5, playoff: true))
        XCTAssertNil(stop(timeouts: 0, quarter: 5))
        XCTAssertNil(stop(distance: 58, quarter: 5))
        XCTAssertNil(stop(clock: 0, quarter: 5))
        XCTAssertNil(stop(margin: 3))
        XCTAssertNil(stop(margin: -3))
    }

    func testRegularOvertimeTimeoutLeadsToTheSameClubsActualKick() throws {
        var savedKick = false, usedTimeoutNeedingTouchdown = false
        let clubs = Career(seed: 64511).clubs
        // Start tied on the final regulation snap. Each case then plays the overtime kickoff and both actual drives.
        let matchups: [(home: Int, away: Int, seed: UInt64)] = [
            (22, 5, 64511227), (18, 21, 64511047), (17, 0, 64511017), (0, 15, 64511000),
            (20, 3, 64511020), (7, 22, 64511007)
        ]
        // Keep playing actual overtime series until both clock decisions occur as play outcomes evolve.
        let furtherGames: [(Int, Int, UInt64)] = (0..<384).map { index in
            let home = index % clubs.count
            return (home, (home + 15) % clubs.count, UInt64(64_511_000 + index))
        }
        for (home, away, seed) in matchups + furtherGames {
            if savedKick && usedTimeoutNeedingTouchdown { break }
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed, fourthQuarterSeconds: 1,
                                        homeDriveAt: 25, homeTimeouts: 0)
            let plays = game.finish().events.filter { $0.quarter == 5 }
            var points = [home: 0, away: 0], timeouts = [home: 2, away: 2]
            for (index, (play, next)) in zip(plays, plays.dropFirst()).enumerated() {
                let other = play.offenseID == home ? away : home
                let margin = points[play.offenseID, default: 0] - points[other, default: 0]
                if let clock = play.timeoutClock {
                    XCTAssertEqual(play.timeoutTeam, play.offenseID)
                    XCTAssertTrue((-3...0).contains(margin))
                    XCTAssertTrue([PlayKind.completion, .sack, .run, .scramble].contains(play.kind))
                    XCTAssertTrue((1...3).contains(clock))
                    XCTAssertEqual(next.seconds, clock)
                    XCTAssertEqual(next.offenseID, play.offenseID)
                    XCTAssertEqual(next.spot, play.spot + play.yards)
                    // A foul before the snap of the kick (#340) moves the ball; the same club still kicks.
                    let kick = try XCTUnwrap(plays.dropFirst(index + 1).first { $0.preSnapFoul == nil && $0.kickSnapFoul == nil })
                    XCTAssertEqual(kick.offenseID, play.offenseID)
                    XCTAssertEqual(kick.seconds, clock)
                    XCTAssertTrue(kick.kind == .fieldGoal || kick.kind == .missedKick)
                    let kicker = try XCTUnwrap(clubs[kick.offenseID].players.first { $0.id == kick.carrierID })
                    // Beyond his ordinary range, only a specialist's last-snap attempt the kick rule allows.
                    let distance = 117 - kick.spot
                    if distance > 49 + Int(kicker.skills.power / 6.5) {
                        XCTAssertTrue(Placekicking(kicker).finalSnapKick(distance: distance, quarter: 5, seconds: clock,
                                                                         margin: margin, playoff: false))
                    }
                    savedKick = true
                }
                if let team = play.timeoutTeam {
                    XCTAssertGreaterThan(timeouts[team, default: 0], 0)
                    timeouts[team, default: 0] -= 1
                    if margin < -3 && team == play.offenseID {
                        XCTAssertEqual(next.offenseID, team)
                        XCTAssertFalse([PlayKind.fieldGoal, .missedKick].contains(next.kind))
                        usedTimeoutNeedingTouchdown = true
                    }
                }
                points[home, default: 0] += play.points(for: home)
                points[away, default: 0] += play.points(for: away)
            }
        }
        XCTAssertTrue(savedKick)
        XCTAssertTrue(usedTimeoutNeedingTouchdown)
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
                // Past the practiced line, a final-snap kick still has to be within reach of the leg.
                XCTAssertLessThanOrEqual(Double(117 - next.spot), 55 + specialist.skills.power / 6.5)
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
