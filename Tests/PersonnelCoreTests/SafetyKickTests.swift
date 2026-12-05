import Foundation
import XCTest
@testable import PersonnelCore

final class SafetyKickTests: XCTestCase {
    func testSafetyKickUsesTheScoredOnClubAndFilesTheReceivingSpot() throws {
        let league = Career(seed: 81802)
        let home = league.clubs[0], away = league.clubs[1]
        var returned = false, dead = false, onside = false, penalized = false
        for seed in 1...4800 {
            if returned && dead && onside && penalized { break }
            let late = seed.isMultiple(of: 2)
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed),
                fourthQuarterSeconds: late ? 60 : 480, homeDriveAt: 1, homeTimeouts: late ? 0 : 3, homeDeficit: 1)
            guard let score = game.advance(), score.kind == .sack, score.points == 2 else { continue }
            XCTAssertEqual(score.scoringTeam, away.id)
            XCTAssertEqual(game.record.awayPoints, 3)
            let kick = try XCTUnwrap(game.advance())
            let restart = try XCTUnwrap(kick.safetyKick)
            XCTAssertEqual(kick.kind, .kickoff)
            XCTAssertEqual(restart.kickingClub, home.id)
            XCTAssertTrue(kick.defensiveUnit.contains(restart.kickerID))
            XCTAssertEqual(kick.offenseID, away.id)
            XCTAssertEqual(kick.offensiveUnit.count, 11)
            XCTAssertEqual(kick.defensiveUnit.count, 11)
            XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(kick)), kick)
            guard kick.points == 0, !game.record.final, let next = game.advance() else { continue }
            if let attempt = kick.onside {
                onside = true
                XCTAssertEqual(attempt.kickerID, restart.kickerID)
                XCTAssertEqual(kick.spot, 100 - 20 - attempt.distance)
                XCTAssertEqual(next.offenseID, attempt.recoveringClub)
            } else if let returner = kick.returnerID, let gain = kick.returnYards {
                returned = true
                XCTAssertTrue(kick.offensiveUnit.contains(returner))
                XCTAssertEqual(kick.spot, 80 - (restart.distance ?? 0))
                let returnEnd = kick.spot + gain
                if let flag = kick.kickReturnFoul {
                    let expected: Int
                    if flag.kind.receivingTeamFouled {
                        XCTAssertTrue(kick.offensiveUnit.contains(flag.offenderID))
                        let spot = min(flag.foulSpot, returnEnd)
                        expected = max(1, spot - min(10, spot / 2))
                    } else {
                        XCTAssertTrue(kick.defensiveUnit.contains(flag.offenderID))
                        expected = returnEnd + min(15, (100 - returnEnd) / 2)
                    }
                    XCTAssertEqual(flag.enforcedSpot, expected)
                    XCTAssertEqual(next.spot, expected)
                    penalized = true
                } else {
                    XCTAssertEqual(next.spot, returnEnd)
                }
                XCTAssertEqual(next.offenseID, away.id)
                XCTAssertGreaterThan(kick.seconds, next.seconds)
                XCTAssertEqual(game.record.players[returner]?.returnBreakdown?.kickoffs.yards, gain)
            } else {
                dead = true
                XCTAssertEqual(next.spot, restart.shortOfZone == true ? max(50, kick.spot) : 35)
                if restart.shortOfZone != true { XCTAssertEqual(kick.spot, next.spot) }
                XCTAssertEqual(next.seconds, kick.seconds)
            }
        }
        XCTAssertTrue(returned)
        XCTAssertTrue(dead)
        XCTAssertTrue(onside)
        XCTAssertTrue(penalized)
    }

    func testOrdinarySackSafetyOnTheLastDownEndsRegulation() throws {
        let league = Career(seed: 81802)
        var witnessed = false
        for seed in 1...180 {
            var game = try FootballGame(home: league.clubs[0], away: league.clubs[1], seed: UInt64(seed),
                fourthQuarterSeconds: 1, homeDriveAt: 1, homeTimeouts: 0, homeDeficit: 1)
            guard let score = game.advance(), score.kind == .sack, score.points == 2 else { continue }
            XCTAssertEqual(score.scoringSeconds, 0)
            XCTAssertEqual(game.record.awayPoints, 3)
            XCTAssertTrue(game.record.final)
            XCTAssertNil(game.advance())
            witnessed = true
            break
        }
        XCTAssertTrue(witnessed)
    }
}
