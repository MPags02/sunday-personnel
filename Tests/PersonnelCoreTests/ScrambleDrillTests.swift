import XCTest
@testable import PersonnelCore

final class ScrambleDrillTests: XCTestCase {
    func testOnlyAQuarterbackBehindTheLineCanExtendThePlayToAnOnFieldReceiver() throws {
        let clubs = Career(seed: 64513).clubs
        var found = Set<String>()
        for i in 0..<128 {
            let home = clubs[i % 32], away = clubs[(i % 32 + i / 32 + 1) % 32]
            var game = try FootballGame(home: home, away: away, seed: 64_513_000 + UInt64(i))
            var calls = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, id, matchup, seed in calls[id] = (matchup, seed) }
            for play in game.finish().events {
                guard let pass = play.pass else { continue }
                if pass.result == .scrambled {
                    XCTAssertNil(pass.extendedThrow)
                    XCTAssertNil(play.targetID)
                    found.insert("run")
                }
                guard let chart = pass.extendedThrow, var (matchup, seed) = calls[play.id] else { continue }
                XCTAssertTrue(pass.pressured)
                XCTAssertGreaterThan(pass.actionTime, pass.pressureTime)
                XCTAssertGreaterThan(chart.yardsBehindLine, 0)
                XCTAssertTrue([.caught, .incomplete, .intercepted].contains(pass.result))
                XCTAssertEqual(pass.targetOpen, chart.receiverOpen)
                XCTAssertNil(pass.screen)
                XCTAssertNil(pass.scrambleLane)
                let target = try XCTUnwrap(play.targetID), defender = try XCTUnwrap(play.targetDefender)
                XCTAssertTrue(play.offensiveUnit.contains(target))
                XCTAssertTrue(play.defensiveUnit.contains(defender))
                if pass.secondRead?.targeted == true {
                    XCTAssertEqual(target, matchup.secondRoute?.receiver.id)
                    XCTAssertEqual(defender, matchup.secondRoute?.defender.id)
                    found.insert("second receiver")
                } else {
                    XCTAssertEqual(target, matchup.receiver.id)
                    found.insert("first receiver")
                }
                let replay = Passing.resolve(matchup, seed: seed)
                XCTAssertEqual(replay.extendedThrow, chart)
                XCTAssertEqual(replay.result, pass.result)
                XCTAssertEqual(replay.targetAirYards, pass.targetAirYards)
                matchup.escapeAssignments = nil
                let ordinary = Passing.resolve(matchup, seed: seed)
                XCTAssertNil(ordinary.extendedThrow)
                if ordinary.result == .scrambled { found.insert("passed up a run") }
                if ordinary.target == .outlet { found.insert("passed up an outlet") }
                if pass.result == .intercepted { found.insert("interception") }
                if pass.result == .incomplete { found.insert("miss") }
                if pass.result == .caught { found.insert("catch") }
                let file = play.film(name: { String($0) })
                XCTAssertTrue(file.chart.contains { $0.label == "After escaping" })
                var legacy = play
                legacy.pass?.extendedThrow = nil
                let reopened = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(legacy))
                XCTAssertNil(reopened.pass?.extendedThrow)
            }
            if found.count == 8 { break }
        }
        XCTAssertEqual(found, ["run", "first receiver", "second receiver", "passed up a run", "passed up an outlet", "interception", "miss", "catch"])
    }
}
