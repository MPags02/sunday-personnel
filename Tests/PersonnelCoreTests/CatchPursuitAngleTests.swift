import Foundation
import XCTest
@testable import PersonnelCore

final class CatchPursuitAngleTests: XCTestCase {
    func testTheMarkedReceiverCanTurnUpfieldWhileAWellPositionedDefenderStillStopsHim() throws {
        let clubs = Career(seed: 64513).clubs
        // Filed opening snaps from five ordinary drives with 1:18 remaining.
        let examples: [(home: Int, away: Int, seed: UInt64, receiver: Int, defender: Int,
                        air: Int, yards: Int, leverage: CatchLeverage, second: Bool)] = [
            (6, 10, 84100038, 610, 1042, 10, 10, .inFront, false),       // Maxwell Beasley in front of Luis Jackson.
            (17, 27, 84100241, 1716, 2749, 23, 23, .alongside, false),  // Donovan Reed stayed with Clayton Ward.
            (25, 2, 84101113, 2510, 245, 10, 18, .trailing, false),     // Everett Khan turned upfield.
            (2, 24, 85106338, 213, 2449, 21, 45, .trailing, true),      // The second read beat his man and reached the sideline.
            (27, 5, 84190907, 2710, 543, 25, 31, .trailing, true)       // Here the support defender stayed in play.
        ]
        for x in examples {
            var game = try FootballGame(home: clubs[x.home], away: clubs[x.away], seed: x.seed,
                                        fourthQuarterSeconds: 78, homeDriveAt: 47, homeTimeouts: 1, homeDeficit: 6)
            var yardsWithoutHelp: Int?
            game.observePass = { _, _, matchup, draw in
                var solo = matchup
                solo.catchSupport = nil
                yardsWithoutHelp = Passing.resolve(solo, seed: draw).yards
            }
            let play = try XCTUnwrap(game.advance())
            let pass = try XCTUnwrap(play.pass)
            XCTAssertEqual(play.kind, .completion)
            XCTAssertEqual(play.targetID, x.receiver)
            XCTAssertEqual(play.targetDefender, x.defender)
            XCTAssertEqual(pass.catchPointDefenderID, x.defender)
            XCTAssertEqual(pass.secondRead?.targeted == true, x.second)
            XCTAssertEqual(pass.targetAirYards, x.air)
            XCTAssertEqual(yardsWithoutHelp, x.yards)
            if x.seed == 84101113 {
                XCTAssertEqual(play.yards, 17)
                XCTAssertEqual(play.tackle?.playerID, x.defender)
                let helper = try XCTUnwrap(play.tackle?.assistID)
                XCTAssertNotEqual(helper, x.defender)
                XCTAssertTrue(play.defensiveUnit.contains(helper))
            } else {
                XCTAssertEqual(play.yards, x.yards)
                XCTAssertNil(play.tackle?.assistID)
            }
            XCTAssertEqual(pass.catchLeverage, x.leverage)
            XCTAssertNil(pass.breakupByID)
            XCTAssertEqual(game.record.players[x.receiver]?.receivingYards, play.yards)
            let film = play.film { String($0) }
            let afterCatch = film.chart.filter { $0.label == "After catch" }
            XCTAssertEqual(afterCatch.map(\.value), ["\(play.yards - x.air) yd · \(x.leverage.rawValue)"])
            XCTAssertTrue((film.credits + film.chart).contains { $0.label == "In coverage" && $0.value == String(x.defender) })
            if x.second {
                XCTAssertEqual(pass.catchPursuit?.beatenDefenderID, x.defender)
                if x.seed == 85106338 {
                    XCTAssertEqual(play.ranOutOfBounds, true)
                    XCTAssertNil(play.tackle)
                    XCTAssertNil(pass.catchPursuit?.supportTacklerID)
                } else {
                    XCTAssertEqual(pass.catchPursuit?.supportTacklerID, 548)
                    XCTAssertEqual(play.tackle?.playerID, 548)
                    XCTAssertTrue(play.defensiveUnit.contains(548))
                }
            }

            let encoded = try PropertyListEncoder().encode(play)
            let reopened = try PropertyListDecoder().decode(PlayEvent.self, from: encoded)
            XCTAssertEqual(reopened.pass?.catchLeverage, x.leverage)
            var older = play
            older.pass?.catchLeverage = nil
            let oldFile = try PropertyListEncoder().encode(older)
            let legacy = try PropertyListDecoder().decode(PlayEvent.self, from: oldFile)
            XCTAssertNil(legacy.pass?.catchLeverage)
            let previous = legacy.film { String($0) }.chart.filter { $0.label == "After catch" }
            XCTAssertEqual(previous.map(\.value), play.yards > x.air ? ["\(play.yards - x.air) yd"] : [])
        }
    }
}
