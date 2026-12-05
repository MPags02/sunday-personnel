import XCTest
@testable import PersonnelCore

final class ReceivingFourthDownForecastTests: XCTestCase {
    func testTheDefenseKeepsItsTimeoutWhenTheOffenseIsLikelyToGoOnFourthAndThree() throws {
        let clubs = Career(seed: 69504).clubs
        var home = clubs[19], away = clubs[20]
        home.plan.fourthDownWillingness = 1
        away.plan.aggression = 1
        for index in home.players.indices {
            if home.players[index].position == .qb {
                home.players[index].skills.technique = 99
                home.players[index].skills.awareness = 99
            }
            if home.players[index].position == .p {
                home.players[index].skills.power = 35
            }
        }
        for index in away.players.indices where away.players[index].position == .cb {
            away.players[index].skills.technique = 35
        }

        var attempts = 0
        for trial in 0..<512 where attempts < 3 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(441_000 + trial),
                                       regulationQuarter: 2, seconds: 111, homeDriveAt: 43,
                                       homeTimeouts: 2, homeDown: 3, yardsToGo: 5, awayTimeouts: 3)
            let third = try XCTUnwrap(game.advance())
            let fourth = try XCTUnwrap(game.advance())
            guard [.run, .completion, .sack, .scramble].contains(third.kind),
                  third.ranOutOfBounds != true, third.injuredID == nil,
                  fourth.quarter == 2, fourth.down == 4, fourth.offenseID == home.id,
                  fourth.spot == 45, fourth.toGo == 3, fourth.kind != .punt else { continue }
            attempts += 1
            XCTAssertNil(third.receivingTimeoutAt, "Trial \(trial): the defense expects a fourth-down attempt.")
        }
        XCTAssertEqual(attempts, 3)
    }
}
