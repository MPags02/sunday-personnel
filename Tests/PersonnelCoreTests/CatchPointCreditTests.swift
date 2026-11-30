import XCTest
@testable import PersonnelCore

final class CatchPointCreditTests: XCTestCase {
    func testTheNearSafetyCanPlayTheBallWhileTheOriginalReceiverAssignmentStaysVisible() throws {
        let clubs = Career(seed: 64513).clubs
        var examples = Set<String>()
        // Start with three filed interceptions, breakups or catches involving a help defender.
        let seeds = [UInt64(2), 32, 318] + Array(UInt64(0)..<512)
        for seed in seeds {
            let home = clubs[Int(seed) % 32], away = clubs[(Int(seed) % 32 + 1 + Int(seed) / 32 % 16) % 32]
            var game = try FootballGame(home: home, away: away, seed: 64513000 + seed)
            var calls = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, index, matchup, draw in calls[index] = (matchup, draw) }
            let result = game.finish()
            for play in result.events {
                guard let pass = play.pass, let actual = pass.catchPointDefenderID else { continue }
                XCTAssertTrue(play.defensiveUnit.contains(actual))
                XCTAssertNotEqual(actual, pass.blitz?.rusherID)
                if actual == play.targetDefender { examples.insert("original defender"); continue }
                XCTAssertNotEqual(actual, play.runSupportID)
                if pass.secondRead?.targeted == true {
                    XCTAssertNotEqual(actual, play.coverID)
                }
                let saved = try XCTUnwrap(calls[play.id])
                var unassisted = saved.0
                unassisted.routeSupport = nil
                let single = Passing.resolve(unassisted, seed: saved.1)
                XCTAssertEqual(single.actionTime, pass.actionTime)
                XCTAssertEqual(single.pressureTime, pass.pressureTime)
                XCTAssertEqual(single.result, pass.result)
                XCTAssertEqual(single.yards, pass.yards)
                XCTAssertEqual(single.targetAirYards, pass.targetAirYards)
                XCTAssertEqual(single.drop, pass.drop)
                let file = play.film { String($0) }
                let facts = file.credits + file.chart
                XCTAssertTrue(facts.contains { $0.label == "In coverage" && $0.value == play.targetDefender.map(String.init) })
                if play.kind == .interception {
                    XCTAssertEqual(play.defenderID, actual)
                    XCTAssertGreaterThan(result.players[actual]?.interceptionsMade ?? 0, 0)
                    XCTAssertTrue(facts.contains { $0.label == "Interception" && $0.value == String(actual) })
                    examples.insert("interception")
                } else if pass.breakupByID != nil {
                    XCTAssertEqual(pass.breakupByID, actual)
                    XCTAssertGreaterThan(result.players[actual]?.passBreakups ?? 0, 0)
                    XCTAssertTrue(facts.contains { $0.label == "Breakup" && $0.value == String(actual) })
                    examples.insert("breakup")
                } else {
                    XCTAssertTrue(file.chart.contains { $0.label == "Closest defender" && $0.value == String(actual) })
                    examples.insert("arrival")
                }
                var earlier = play
                earlier.pass?.catchPointDefenderID = nil
                let decoded = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(earlier))
                XCTAssertNil(decoded.pass?.catchPointDefenderID)
            }
            if examples.count == 4 { break }
        }
        XCTAssertEqual(examples, ["arrival", "breakup", "interception", "original defender"])
    }
}
