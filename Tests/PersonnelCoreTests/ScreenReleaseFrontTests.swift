import XCTest
@testable import PersonnelCore

final class ScreenReleaseFrontTests: XCTestCase {
    func testReadingThePullRewardsRecognitionAndARealCenterCanSlowTheRusher() {
        let clubs = Career(seed: 64513).clubs
        let back = clubs[0].depth(at: .rb)[0], guardPlayer = clubs[0].depth(at: .og)[0]
        let original = clubs[1].depth(at: .s)[0]
        var fast = clubs[1].depth(at: .dt)[0], slow = fast, center = clubs[0].depth(at: .c)[0]
        fast.skills.awareness = 88
        fast.skills.technique = 86
        fast.skills.speed = 78
        slow.skills.awareness = 47
        slow.skills.technique = 54
        slow.skills.speed = 55
        center.skills.awareness = 88
        center.skills.technique = 90
        let field = ThrowGeometry(depthBehindLine: 8, lateralDistance: 10, airYards: -4)
        func hits(_ player: Athlete, _ center: Athlete?) -> (total: Int, sheds: Int) {
            let release = ScreenReleaseFront(rusher: player, availableCenter: center, startingWidth: 2.6)
            var total = 0, sheds = 0
            for seed in UInt64(1)...2048 {
                if let result = release.reaches(back, before: original, soloYards: 12, escort: guardPlayer, geometry: field,
                                                left: false, release: 2.9, flight: 0.45, seed: seed) {
                    XCTAssertEqual(result.chart.rusherID, player.id)
                    if let id = result.chart.centerID {
                        XCTAssertEqual(id, center?.id)
                        sheds += 1
                    }
                    total += 1
                }
            }
            return (total, sheds)
        }
        let alert = hits(fast, nil), late = hits(slow, nil), blocked = hits(fast, center)
        XCTAssertGreaterThan(alert.total, late.total)
        XCTAssertGreaterThan(alert.total, blocked.total)
        XCTAssertEqual(alert.sheds, 0)
        XCTAssertGreaterThan(blocked.sheds, 0)
    }

    func testAnEarlyScreenStopChangesTheYardsAndKeepsTheActualBlockCatchAndTackleOnReload() throws {
        let clubs = Career(seed: 64513).clubs
        var recovered = 0
        for seed in UInt64(73000)..<73128 {
            var game = try FootballGame(home: clubs[0], away: clubs[1], seed: seed)
            var controls = [Int: PassEvidence]()
            game.observePass = { _, id, matchup, seed in
                guard matchup.screen?.releasedFront != nil else { return }
                var control = matchup
                control.screen?.releasedFront = nil
                controls[id] = Passing.resolve(control, seed: seed)
            }
            let book = game.finish()
            for play in book.events {
                guard let pass = play.pass, let recovery = pass.screenRecovery else { continue }
                let control = try XCTUnwrap(controls[play.id])
                XCTAssertEqual(pass.result, .caught)
                XCTAssertEqual(control.result, pass.result)
                XCTAssertEqual(control.targetAirYards, pass.targetAirYards)
                XCTAssertEqual(control.actionTime, pass.actionTime)
                XCTAssertEqual(control.screenBlock, pass.screenBlock)
                XCTAssertTrue(play.defensiveUnit.contains(recovery.rusherID))
                XCTAssertNotEqual(recovery.rusherID, play.rusherID)
                XCTAssertNotEqual(recovery.rusherID, pass.otherRush?.rusherID)
                if let id = recovery.centerID { XCTAssertTrue(play.offensiveUnit.contains(id)) }
                if play.points != 0 || play.ranOutOfBounds == true {
                    XCTAssertNil(play.tackle)
                    continue
                }
                XCTAssertEqual(play.tackle, TackleCredit(playerID: recovery.rusherID))
                XCTAssertGreaterThan(book.players[recovery.rusherID]?.recordedTackles?.solo ?? 0, 0)
                let data = try JSONEncoder().encode(play)
                let restored = try JSONDecoder().decode(PlayEvent.self, from: data)
                let fact = try XCTUnwrap(restored.film(name: String.init).chart.first { $0.label == "Read the screen" })
                XCTAssertTrue(fact.value.contains(String(recovery.rusherID)))
                XCTAssertTrue(fact.value.contains(String(try XCTUnwrap(pass.screenBlock).blockerID)))
                var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
                var oldPass = try XCTUnwrap(legacy["pass"] as? [String: Any])
                oldPass.removeValue(forKey: "screenRecovery")
                legacy["pass"] = oldPass
                let prior = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: legacy))
                XCTAssertEqual(prior.tackle, play.tackle)
                XCTAssertNil(prior.pass?.screenRecovery)
                XCTAssertFalse(prior.film(name: String.init).chart.contains { $0.label == "Read the screen" })
                if pass.yards < control.yards { recovered += 1 }
            }
            if recovered >= 3 { break }
        }
        XCTAssertGreaterThan(recovered, 0)
    }
}
