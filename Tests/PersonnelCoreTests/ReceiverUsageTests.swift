import XCTest
@testable import PersonnelCore

final class ReceiverUsageTests: XCTestCase {
    func testReceivingDepthUsesTheActualTargetAndExcludesRunAfterCatch() throws {
        let career = Career(seed: 6412)
        var seen = Set<String>()
        for seed in 1...40 {
            var match = try FootballGame(home: career.clubs[4], away: career.clubs[8], seed: UInt64(seed))
            let game = match.finish()
            var targets: [Int: [(air: Int, caught: Bool)]] = [:]
            for play in game.events {
                guard let pass = play.pass else { continue }
                guard let id = play.targetID else {
                    XCTAssertNil(pass.targetAirYards)
                    continue
                }
                let air = try XCTUnwrap(pass.targetAirYards)
                XCTAssertTrue([PlayKind.completion, .incompletion, .interception].contains(play.kind))
                if let second = pass.secondRead, second.targeted {
                    XCTAssertEqual(id, second.receiverID)
                    XCTAssertNotEqual(id, play.firstReadID)
                    seen.insert("second read")
                }
                if pass.target == .outlet { XCTAssertLessThan(air, 20); seen.insert("outlet") }
                let caught = play.kind == .completion
                if caught { XCTAssertLessThanOrEqual(min(air, 100 - play.spot), play.yards) }
                if caught && air < 20 && play.yards >= 20 { seen.insert("long gain on a short target") }
                if play.kind == .incompletion && air >= 20 { seen.insert("deep miss") }
                if play.kind == .interception && air >= 20 { seen.insert("deep interception") }
                targets[id, default: []].append((air, caught))
            }
            for (id, passes) in targets {
                let outlet = try XCTUnwrap(game.players[id]?.film?.outletTargets)
                let actual = game.events.filter { $0.targetID == id && $0.pass?.target == .outlet }
                XCTAssertEqual(outlet.chartedTargets, passes.count)
                XCTAssertEqual(outlet.outlets, actual.count)
                XCTAssertEqual(outlet.catches, actual.filter { $0.kind == .completion }.count)
                let line = try XCTUnwrap(game.players[id])
                let depth = try XCTUnwrap(line.film?.receivingDepth)
                XCTAssertEqual(depth.targets, line.targets)
                XCTAssertEqual(depth.catches, line.catches)
                XCTAssertEqual(depth.deepTargets, passes.filter { $0.air >= 20 }.count)
                XCTAssertEqual(depth.deepCatches, passes.filter { $0.air >= 20 && $0.caught }.count)
            }
        }
        XCTAssertEqual(seen, ["second read", "outlet", "long gain on a short target", "deep miss", "deep interception"])
    }

    func testOldAndMixedSeasonSamplesLeaveEarlierTargetDepthUncharted() throws {
        var line = PlayerLine()
        line.targets = 4
        line.film = FilmCounts()
        let oldData = try PropertyListEncoder().encode(line)
        line = try PropertyListDecoder().decode(PlayerLine.self, from: oldData)
        XCTAssertEqual(line.receivingDepthSummary, "4 targets uncharted")

        var depth = ReceivingDepth()
        depth.record(airYards: 19, caught: true)
        depth.record(airYards: 20, caught: false)
        depth.record(airYards: 28, caught: true)
        var fresh = FilmCounts()
        fresh.receivingDepth = depth
        line.targets += 3
        line.film?.merge(fresh)
        XCTAssertEqual(line.receivingDepthSummary, "Under 20 air yd 1/1 · 20+ air yd 1/2 · 4 uncharted")
        XCTAssertTrue(line.boxFacts.contains("Catches/targets · Under 20 air yd 1/1 · 20+ air yd 1/2 · 4 uncharted"))
    }
}
