import XCTest
@testable import PersonnelCore

final class BroadcastBoxScoreTests: XCTestCase {
    func testEveryRevealedPlayMatchesTheStatisticsRecordedLive() throws {
        for seed: UInt64 in [72431, 918, 31] {
            let league = Career(seed: seed)
            for fixture in league.schedule.prefix(3) {
                var live = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: seed &* 1000 &+ UInt64(fixture.id))
                var snapshots: [GameRecord] = []
                while !live.record.final {
                    _ = live.advance()
                    snapshots.append(live.record)
                }
                let game = live.record
                XCTAssertEqual(game.through(game.events.count), game)
                for snapshot in snapshots where snapshot.events.count < game.events.count {
                    let count = snapshot.events.count
                    let revealed = game.through(count)
                    guard revealed.players == snapshot.players, revealed.homePoints == snapshot.homePoints,
                          revealed.awayPoints == snapshot.awayPoints else {
                        XCTFail("Seed \(seed), fixture \(fixture.id), play \(count) differs from the live box score.")
                        return
                    }
                    XCTAssertFalse(revealed.final)
                }
                // Replaying the last play reaches the same totals as the finished game.
                var rebuilt = game.through(game.events.count - 1)
                rebuilt.append(try XCTUnwrap(game.events.last))
                XCTAssertEqual(rebuilt.players, game.players)
                XCTAssertEqual([rebuilt.awayPoints, rebuilt.homePoints], [game.awayPoints, game.homePoints])
            }
        }
    }

    func testBoxScoreBeforeKickoffAndAfterOnePlayHidesTheRest() throws {
        let league = Career(seed: 918)
        var match = try FootballGame(home: league.clubs[0], away: league.clubs[1], seed: 918)
        let game = match.finish()
        for count in [-1, 0] {
            let opening = game.through(count)
            XCTAssertTrue(opening.events.isEmpty && opening.players.isEmpty)
            XCTAssertEqual([opening.awayPoints, opening.homePoints], [0, 0])
            XCTAssertTrue(opening.participants(for: game.homeID).isEmpty)
        }
        let first = game.through(1)
        XCTAssertEqual(first.events, Array(game.events.prefix(1)))
        XCTAssertFalse(first.final)
        XCTAssertLessThan(first.participants(for: game.homeID).count, game.participants(for: game.homeID).count)
        XCTAssertEqual(game.through(game.events.count + 5), game)
    }
}
