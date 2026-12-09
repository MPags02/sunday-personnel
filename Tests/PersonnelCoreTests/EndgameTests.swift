import XCTest
@testable import PersonnelCore

final class EndgameTests: XCTestCase {
    func testCoachWeighsTimeForAStopAndPossessionsNeeded() {
        func declares(_ clock: Int, _ deficit: Int, _ stops: Int, _ aggression: Double, quarter: Int = 4) -> Bool {
            OnsideKick.shouldDeclare(quarter: quarter, seconds: clock, deficit: deficit, timeouts: stops, aggression: aggression)
        }
        XCTAssertTrue(declares(32, 8, 0, 0))
        XCTAssertTrue(declares(32, 8, 3, 0))
        XCTAssertFalse(declares(100, 8, 3, 0))
        XCTAssertTrue(declares(100, 8, 3, 1))
        XCTAssertTrue(declares(110, 8, 1, 0))
        // Two scores need the ball twice, so the kick comes minutes earlier; with no time for both, it is not tried.
        XCTAssertTrue(declares(270, 14, 2, 0.5))
        XCTAssertFalse(declares(480, 14, 2, 0.5))
        XCTAssertFalse(declares(20, 14, 0, 0.5))
        XCTAssertFalse(declares(160, 3, 2, 0.5))
        XCTAssertTrue(declares(160, 17, 2, 0.5))
        XCTAssertFalse(declares(12, 0, 0, 1))
        XCTAssertFalse(declares(12, -3, 0, 1))
        XCTAssertFalse(declares(12, 7, 0, 1, quarter: 2))
    }

    func testRecoveryDependsOnKickerCoverageAndHandsTeam() throws {
        let roster = try AvailableRoster(Career(seed: 681).clubs[0])
        var kicker = roster.specialist(.k), chaser = roster.specialist(.cb), receiver = roster.specialist(.wr)
        kicker.skills.technique = 40
        chaser.skills.speed = 40
        receiver.skills.hands = 40
        let original = OnsideKick.recoveryChance(kicker: kicker, chaser: chaser, receiver: receiver)
        kicker.skills.technique = 90
        let placed = OnsideKick.recoveryChance(kicker: kicker, chaser: chaser, receiver: receiver)
        chaser.skills.speed = 90
        let pursuit = OnsideKick.recoveryChance(kicker: kicker, chaser: chaser, receiver: receiver)
        receiver.skills.hands = 90
        XCTAssertGreaterThan(placed, original)
        XCTAssertGreaterThan(pursuit, placed)
        XCTAssertLessThan(OnsideKick.recoveryChance(kicker: kicker, chaser: chaser, receiver: receiver), pursuit)
        XCTAssertEqual(Set(roster.handsTeam.map(\.id)).count, 11)
        XCTAssertTrue(roster.handsTeam.allSatisfy { $0.weeksOut == 0 })
    }

    func testRecoveredBallStartsTheRightDriveAndWalkoffTouchdownsEndAtSix() throws {
        var won = 0, lost = 0, short = 0, walkoffs = 0
        // Check both recoveries and the walk-off in full games. Final-play tries have their own goal-line fixture.
        for seed in 0..<32 {
            if seed >= 8 && min(won, lost, short, walkoffs) > 0 { break }
            let league = Career(seed: UInt64(93_017 + seed * 223))
            for i in 0..<128 {
                let home = league.clubs[i % 32], away = league.clubs[(i % 32 + 5 + 2 * (i / 32)) % 32]
                var game = try FootballGame(home: home, away: away, seed: UInt64(70_111 + seed * 29_483 + i * 241))
                let result = game.finish()
                var score = [home.id: 0, away.id: 0]
                var recovered: [Int: Int] = [:]
                for (index, play) in result.events.enumerated() {
                    if let kick = play.onside {
                        let ours = kick.recoveringClub == kick.kickingClub
                        if ours { won += 1 } else { lost += 1 }
                        if kick.distance < 10 { short += 1; XCTAssertFalse(ours) }
                        recovered[kick.recovererID, default: 0] += 1
                        XCTAssertEqual(BoxStat.onside.contribution(play, for: kick.kickingClub), ours ? 1 : 0)
                        XCTAssertNil(BoxStat.onside.contribution(play, for: play.offenseID))
                        XCTAssertNil(play.returnerID)
                        XCTAssertEqual(play.filmClubID, kick.recoveringClub)
                        XCTAssertEqual(play.filmYards, "\(kick.distance) kick")
                        XCTAssertTrue((ours ? play.defensiveUnit : play.offensiveUnit).contains(kick.recovererID))
                        if index + 1 < result.events.count, result.events[index + 1].quarter == 4 {
                            let next = result.events[index + 1]
                            XCTAssertEqual(next.offenseID, kick.recoveringClub)
                            let kickFrom = play.safetyKick == nil ? 35 : 20
                            let recoverySpot = kickFrom + kick.distance
                            XCTAssertEqual(next.spot, ours ? recoverySpot : 100 - recoverySpot)
                            XCTAssertEqual(next.down, 1)
                            XCTAssertTrue((1...3).contains(play.seconds - next.seconds))
                        }
                    }
                    if let team = play.scoringTeam {
                        let other = team == home.id ? away.id : home.id
                        let afterSix = score[team, default: 0] + 6 - score[other, default: 0]
                        if index == result.events.count - 1 && play.quarter >= 4 && play.points >= 6 {
                            if afterSix > 0 || afterSix < -2 {
                                walkoffs += 1
                                XCTAssertEqual(play.points, 6)
                                XCTAssertTrue(play.detail.contains("without a try"))
                            } else {
                                XCTAssertFalse(play.detail.contains("without a try"))
                            }
                        }
                        score[team, default: 0] += play.points(for: team)
                        score[other, default: 0] += play.points(for: other)
                    }
                }
                XCTAssertEqual(score[home.id], result.homePoints)
                XCTAssertEqual(score[away.id], result.awayPoints)
                XCTAssertEqual(result.players.compactMapValues(\.onsideRecoveries), recovered)
                if let kick = result.events.last(where: { $0.onside != nil }) {
                    var history = league
                    history.userClub = home.id
                    history.fileGame(result, fixture: Fixture(id: i, week: 1, home: home.id, away: away.id))
                    XCTAssertTrue(history.filmArchive?.last?.plays.contains(kick) == true)
                }
            }
        }
        XCTAssertGreaterThan(won, 0)
        XCTAssertGreaterThan(lost, 0)
        XCTAssertGreaterThan(short, 0)
        XCTAssertGreaterThan(walkoffs, 0)
    }

    func testATouchdownOnTheFinalSnapGetsATryWhenAScoreCanChangeTheResult() throws {
        let clubs = Career(seed: 93_017).clubs
        let home = clubs[0], away = clubs[5]
        for deficit in [5, 7, 8] {
            var touchdown: PlayEvent?
            for seed in 0..<128 {
                var game = try FootballGame(home: home, away: away, seed: UInt64(70_111 + seed * 241),
                                            fourthQuarterSeconds: 1, homeDriveAt: 99, homeTimeouts: 0,
                                            homeDeficit: deficit, awayTimeouts: 0)
                if let play = game.advance(), play.scoringTeam == home.id, play.points >= 6 {
                    touchdown = play
                    break
                }
            }
            let play = try XCTUnwrap(touchdown, "Expected a final-play touchdown when trailing by \(deficit)")
            if deficit == 5 {
                XCTAssertEqual(play.points, 6)
                XCTAssertNil(play.tryCall)
                XCTAssertTrue(play.detail.contains("without a try"))
            } else {
                let attempt = try XCTUnwrap(play.tryCall)
                XCTAssertEqual(attempt.afterSix, 6 - deficit)
                if deficit == 8 { XCTAssertTrue(attempt.goForTwo) }
                XCTAssertFalse(play.detail.contains("without a try"))
            }
        }
    }
}
