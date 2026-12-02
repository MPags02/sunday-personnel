import Foundation
import XCTest
@testable import PersonnelCore

final class CatchPursuitAngleTests: XCTestCase {
    private enum Example: CaseIterable {
        case inFront           // A defender in front holds the catch to its air yards.
        case alongside         // A defender alongside does the same on a first-read throw.
        case trailingUpfield   // With the defender trailing, the receiver turns upfield.
        case secondToSideline  // The second read beats his man and reaches the sideline untouched.
        case secondSupport     // The second read beats his man and a support defender makes the tackle.

        var leverage: CatchLeverage? {
            switch self {
            case .inFront: return .inFront
            case .alongside: return .alongside
            case .trailingUpfield: return .trailing
            case .secondToSideline, .secondSupport: return nil
            }
        }
        var second: Bool { self == .secondToSideline || self == .secondSupport }
    }

    private func example(of play: PlayEvent) -> Example? {
        guard play.kind == .completion, let pass = play.pass, pass.breakupByID == nil,
              let defender = play.targetDefender, pass.catchPointDefenderID == defender,
              let air = pass.targetAirYards, let leverage = pass.catchLeverage else { return nil }
        if pass.secondRead?.targeted == true {
            guard pass.catchPursuit?.beatenDefenderID == defender, play.yards > air else { return nil }
            if play.ranOutOfBounds == true, play.tackle == nil, pass.catchPursuit?.supportTacklerID == nil {
                return .secondToSideline
            }
            if let support = pass.catchPursuit?.supportTacklerID, play.tackle?.playerID == support { return .secondSupport }
            return nil
        }
        switch leverage {
        case .inFront where play.yards == air: return .inFront
        case .alongside where play.yards == air: return .alongside
        case .trailing where play.yards > air: return .trailingUpfield
        default: return nil
        }
    }

    func testTheMarkedReceiverCanTurnUpfieldWhileAWellPositionedDefenderStillStopsHim() throws {
        let clubs = Career(seed: 64513).clubs
        // Opening snaps of ordinary drives with 1:18 remaining, trailing by six at the 47 with one timeout.
        // Choose the first snap with each property. Measured over 400,000 openings, the rarest example
        // (second read to the sideline) appeared 9 times, so a 1,000,000-snap cap expects about 22.
        var found: [Example: (play: PlayEvent, game: FootballGame)] = [:]
        for index in 0..<1_000_000 where found.count < Example.allCases.count {
            let home = index % 32, away = (index * 7 + 3) % 32
            guard home != away else { continue }
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 84_100_000 + UInt64(index),
                                        fourthQuarterSeconds: 78, homeDriveAt: 47, homeTimeouts: 1, homeDeficit: 6)
            guard let play = game.advance(), let kind = example(of: play), found[kind] == nil else { continue }
            found[kind] = (play, game)
        }
        XCTAssertEqual(Set(found.keys), Set(Example.allCases))
        for (kind, sample) in found {
            let play = sample.play, game = sample.game
            let pass = try XCTUnwrap(play.pass)
            let receiver = try XCTUnwrap(play.targetID), defender = try XCTUnwrap(play.targetDefender)
            let air = try XCTUnwrap(pass.targetAirYards), leverage = try XCTUnwrap(pass.catchLeverage)
            XCTAssertEqual(play.kind, .completion)
            XCTAssertTrue(play.offensiveUnit.contains(receiver))
            XCTAssertTrue(play.defensiveUnit.contains(defender))
            XCTAssertEqual(pass.catchPointDefenderID, defender)
            XCTAssertEqual(pass.secondRead?.targeted == true, kind.second)
            if let expected = kind.leverage { XCTAssertEqual(leverage, expected) }
            switch kind {
            case .inFront, .alongside: XCTAssertEqual(play.yards, air)
            case .trailingUpfield, .secondToSideline, .secondSupport: XCTAssertGreaterThan(play.yards, air)
            }
            XCTAssertNil(pass.breakupByID)
            XCTAssertEqual(game.record.players[receiver]?.receivingYards, play.yards)
            let film = play.film { String($0) }
            let afterCatch = film.chart.filter { $0.label == "After catch" }
            XCTAssertEqual(afterCatch.map(\.value), ["\(play.yards - air) yd · \(leverage.rawValue)"])
            // The defender in coverage is named on the film.
            XCTAssertTrue((film.credits + film.chart).contains { $0.label == "In coverage" && $0.value == String(defender) })
            if kind.second {
                XCTAssertEqual(pass.catchPursuit?.beatenDefenderID, defender)
                if kind == .secondToSideline {
                    XCTAssertEqual(play.ranOutOfBounds, true)
                    XCTAssertNil(play.tackle)
                    XCTAssertNil(pass.catchPursuit?.supportTacklerID)
                } else {
                    // The named support defender, not the beaten one, makes the tackle.
                    let support = try XCTUnwrap(pass.catchPursuit?.supportTacklerID)
                    XCTAssertNotEqual(support, defender)
                    XCTAssertEqual(play.tackle?.playerID, support)
                    XCTAssertTrue(play.defensiveUnit.contains(support))
                }
            }

            let encoded = try PropertyListEncoder().encode(play)
            let reopened = try PropertyListDecoder().decode(PlayEvent.self, from: encoded)
            XCTAssertEqual(reopened.pass?.catchLeverage, leverage)
            var older = play
            older.pass?.catchLeverage = nil
            let oldFile = try PropertyListEncoder().encode(older)
            let legacy = try PropertyListDecoder().decode(PlayEvent.self, from: oldFile)
            XCTAssertNil(legacy.pass?.catchLeverage)
            let previous = legacy.film { String($0) }.chart.filter { $0.label == "After catch" }
            XCTAssertEqual(previous.map(\.value), play.yards > air ? ["\(play.yards - air) yd"] : [])
        }
    }
}
