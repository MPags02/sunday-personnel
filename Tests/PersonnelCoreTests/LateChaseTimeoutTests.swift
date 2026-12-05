import XCTest
@testable import PersonnelCore

/// #432: a defense trailing late stops the leader's clock only while getting the ball back can still change the game.
final class LateChaseTimeoutTests: XCTestCase {
    func testOneScoreAlwaysChasesAndMoreScoresNeedMoreClock() {
        XCTAssertTrue(FootballGame.defenseStillChases(deficit: 8, atWhistle: 20, down: 2, aggression: 0))
        // Two scores with plenty of clock: an average staff chases; with little left it lets the clock run.
        XCTAssertTrue(FootballGame.defenseStillChases(deficit: 10, atWhistle: 108, down: 3, aggression: 0.5))
        XCTAssertFalse(FootballGame.defenseStillChases(deficit: 10, atWhistle: 50, down: 3, aggression: 0.5))
        // A gambling staff keeps chasing longer than a cautious one.
        let chasers = stride(from: 0.0, through: 1.0, by: 0.1).filter {
            FootballGame.defenseStillChases(deficit: 14, atWhistle: 80, down: 2, aggression: $0)
        }
        XCTAssertFalse(chasers.isEmpty)
        XCTAssertFalse(chasers.contains(0.0))
        XCTAssertTrue(chasers.contains(1.0))
        // Three scores down, almost nobody chases.
        XCTAssertFalse(FootballGame.defenseStillChases(deficit: 20, atWhistle: 100, down: 2, aggression: 0.9))
        // More clock never stops a chase that less clock would keep going.
        for deficit in [9, 16, 17, 24] {
            let byClock = stride(from: 110, through: 5, by: -5).map {
                FootballGame.defenseStillChases(deficit: deficit, atWhistle: $0, down: 2, aggression: 0.6)
            }
            XCTAssertEqual(byClock, byClock.sorted { $0 && !$1 })
        }
    }

    func testPlayedGamesSpendLateDefensiveTimeoutsOnlyWhileTheChaseIsAlive() throws {
        let clubs = Career(seed: 64511).clubs
        var oneScore = 0, longShots = 0, closingKneels = 0
        for fixture in 0..<200 {
            let home = fixture % 32, away = (home + 1 + fixture / 32 % 31) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 64_511_500 &+ UInt64(fixture))
            let book = game.finish()
            var homePoints = 0, awayPoints = 0
            for (index, play) in book.events.enumerated() {
                if play.quarter == 4 && play.kind == .kneel { closingKneels += 1 }
                defer {
                    if play.scoringTeam == book.homeID { homePoints += play.points }
                    else if play.scoringTeam == book.awayID { awayPoints += play.points }
                }
                guard play.quarter == 4, play.seconds <= 110, play.points == 0, let caller = play.timeoutTeam,
                      caller != play.offenseID, play.receivingTimeoutAt == nil,
                      book.events.indices.contains(index + 1), book.events[index + 1].offenseID == play.offenseID else { continue }
                let lead = play.offenseID == book.homeID ? homePoints - awayPoints : awayPoints - homePoints
                guard lead > 0 else { continue }
                let defense = try XCTUnwrap(clubs.first { $0.id == caller })
                if lead <= 8 { oneScore += 1 } else {
                    longShots += 1
                    let atWhistle = book.events[index + 1].seconds
                    XCTAssertTrue(FootballGame.defenseStillChases(deficit: lead, atWhistle: atWhistle,
                        down: book.events[index + 1].down, aggression: defense.plan.aggression))
                }
            }
        }
        XCTAssertGreaterThan(oneScore, 0)
        // Before #432 longer shots stopped the clock about as often as one-score games did.
        XCTAssertLessThan(longShots, oneScore)
        // A leader still kneels out a game the defense has stopped chasing, timeouts or not (NFL about 1.2 a game).
        XCTAssertGreaterThan(closingKneels, 200 * 3 / 4)
    }
}
