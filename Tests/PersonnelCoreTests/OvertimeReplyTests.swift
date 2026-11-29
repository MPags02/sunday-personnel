import XCTest
@testable import PersonnelCore

final class OvertimeReplyTests: XCTestCase {
    func testTrailingReplyRetainsTheBallUnlessAKickCanTie() throws {
        var offenseStayedOn = false
        var gaveTyingKickAChance = false
        var sawPuntWhileTied = false
        for careerSeed in 64511...64512 {
            let clubs = Career(seed: UInt64(careerSeed)).clubs
            // Start tied just before overtime so the actual opening possession and reply occur frequently.
            for offset in 0..<128 {
                let home = (7 + offset * 5) % 32
                let away = (home + 1 + (offset / 16) % 30) % 32
                var game = try FootballGame(home: clubs[home], away: clubs[away],
                                            seed: UInt64(careerSeed * 1000 + offset),
                                            fourthQuarterSeconds: 1, homeDriveAt: 25, homeTimeouts: 0)
                let record = game.finish()
                var homePoints = 0, awayPoints = 0
                for play in record.events where play.quarter >= 5 {
                    let margin = play.offenseID == home ? homePoints - awayPoints : awayPoints - homePoints
                    if play.kind == .punt {
                        XCTAssertGreaterThanOrEqual(margin, 0, "Punting away a trailing reply concedes the game.")
                        sawPuntWhileTied = sawPuntWhileTied || margin == 0
                    } else if play.kind == .fieldGoal || play.kind == .missedKick {
                        XCTAssertGreaterThanOrEqual(margin, -3, "Even a successful field goal would lose.")
                        gaveTyingKickAChance = gaveTyingKickAChance || margin == -3
                    } else if play.down == 4 && margin < 0 && play.kind != .offensivePenalty && play.kind != .defensivePenalty {
                        offenseStayedOn = true
                    }
                    if play.scoringTeam == home { homePoints += play.points }
                    else if play.scoringTeam == away { awayPoints += play.points }
                }
            }
        }
        XCTAssertTrue(offenseStayedOn)
        XCTAssertTrue(gaveTyingKickAChance)
        XCTAssertTrue(sawPuntWhileTied)
    }
}
