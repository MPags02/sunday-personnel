import XCTest
@testable import PersonnelCore

final class DefensiveKickTimeoutTests: XCTestCase {
    func testDefenseCanPayForTheNextPossessionAfterARealThirdDownStop() throws {
        let clubs = Career(seed: 69503).clubs
        let home = clubs[1], away = clubs[2]
        var boughtReplies = 0, arrivedOnOffense = 0
        for trial in 0..<80 {
            func start(defensiveTimeouts: Int) throws -> FootballGame {
                try FootballGame(home: home, away: away, seed: UInt64(88_000 + trial),
                                 fourthQuarterSeconds: 35, homeDriveAt: 72, homeTimeouts: 1,
                                 homeDown: 3, yardsToGo: 15, awayTimeouts: defensiveTimeouts)
            }
            var available = try start(defensiveTimeouts: 1)
            let third = try XCTUnwrap(available.advance())
            guard let whistle = third.receivingTimeoutAt else { continue }
            boughtReplies += 1
            XCTAssertEqual(third.timeoutTeam, away.id)
            XCTAssertNil(third.timeoutClock)
            let possibleLive = (0...5).map { GameClockTiming.liveSeconds(on: third, draw: $0) }
            XCTAssertTrue(possibleLive.contains(third.seconds - whistle))
            let kick = try XCTUnwrap(available.advance())
            XCTAssertEqual(kick.down, 4)
            XCTAssertEqual(kick.spot, third.spot + third.yards)
            XCTAssertEqual(kick.offenseID, home.id)
            XCTAssertEqual(kick.seconds, whistle)
            XCTAssertTrue([.fieldGoal, .missedKick].contains(kick.kind))
            let reply = try XCTUnwrap(available.advance())
            if kick.kind == .fieldGoal {
                XCTAssertEqual(reply.kind, .kickoff)
                let offense = try XCTUnwrap(available.advance())
                if offense.offenseID == away.id { arrivedOnOffense += 1 }
            } else {
                XCTAssertEqual(reply.offenseID, away.id)
                arrivedOnOffense += 1
            }
            var exhausted = try start(defensiveTimeouts: 0)
            let sameThird = try XCTUnwrap(exhausted.advance())
            XCTAssertEqual(sameThird.kind, third.kind)
            XCTAssertEqual(sameThird.yards, third.yards)
            XCTAssertNil(sameThird.receivingTimeoutAt)
            XCTAssertEqual(sameThird.timeoutTeam, home.id)
            XCTAssertEqual(sameThird.timeoutClock, 3)
            let finalKick = try XCTUnwrap(exhausted.advance())
            XCTAssertEqual(finalKick.seconds, 3)
            XCTAssertEqual(finalKick.spot, kick.spot)
            if boughtReplies >= 3 && arrivedOnOffense >= 2 { break }
        }
        XCTAssertGreaterThanOrEqual(boughtReplies, 3)
        XCTAssertGreaterThanOrEqual(arrivedOnOffense, 2)
    }
}
