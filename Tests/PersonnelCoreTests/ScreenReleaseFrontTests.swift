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
            let release = ScreenReleaseFront(rusher: player, availableCenter: center, startingWidth: 2.6, left: false)
            var total = 0, sheds = 0
            for seed in UInt64(1)...2048 {
                if let result = release.reaches(back, before: original, soloYards: 12, escort: guardPlayer, geometry: field,
                                                release: 2.9, flight: 0.45, seed: seed) {
                    XCTAssertEqual(result.chart.rusherID, player.id)
                    XCTAssertLessThanOrEqual(result.yards, 12, "An earlier stop cannot gain more than the original one.")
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
                XCTAssertEqual(pass.screen, .back)
                XCTAssertLessThanOrEqual(pass.yards, control.yards)
                XCTAssertNil(pass.catchPursuit)
                XCTAssertEqual(control.result, pass.result)
                XCTAssertEqual(control.targetAirYards, pass.targetAirYards)
                XCTAssertEqual(control.actionTime, pass.actionTime)
                XCTAssertEqual(control.screenBlock, pass.screenBlock)
                XCTAssertTrue(play.defensiveUnit.contains(recovery.rusherID))
                XCTAssertNotEqual(recovery.rusherID, play.rusherID)
                XCTAssertNotEqual(recovery.rusherID, pass.otherRush?.rusherID)
                if let id = recovery.centerID { XCTAssertTrue(play.offensiveUnit.contains(id)) }
                if play.points != 0 {
                    XCTAssertNil(play.tackle)
                    continue
                }
                XCTAssertEqual(play.tackle, TackleCredit(playerID: recovery.rusherID))
                if play.ranOutOfBounds == true { XCTAssertEqual(play.completionBoundary?.forcedBy, recovery.rusherID) }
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
    /// Only a back screen releases a lineman. Every other screen, and every back screen the front
    /// defender does not reach first, plays out exactly as before.
    func testOnlyABackScreenStopCanChangeAndNothingElseMoves() throws {
        let clubs = Career(seed: 64513).clubs
        var backScreens = 0, others = 0, changed = 0, escapesPastTheRelease = 0
        for fixture in 0..<200 {
            let home = fixture % 32, away = (home + 7 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 52_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                guard let screen = matchup.screen else { return }
                var control = matchup
                control.screen?.releasedFront = nil
                var credit: TackleCredit?, original: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { credit = $0 }
                let solo = Passing.resolve(control, seed: seed) { original = $0 }
                if screen.kind != .back {
                    XCTAssertNil(screen.releasedFront)
                    others += 1
                } else { backScreens += 1 }
                if screen.releasedFront != nil, solo.catchPursuit?.beatenDefenderID != nil {
                    // The back ran through the original tackler. Nobody held him for the front defender to beat.
                    XCTAssertNil(played.screenRecovery)
                    escapesPastTheRelease += 1
                }
                guard let recovery = played.screenRecovery else {
                    XCTAssertEqual(played, solo)
                    XCTAssertEqual(credit, original)
                    return
                }
                changed += 1
                XCTAssertEqual(screen.kind, .back)
                XCTAssertEqual(credit, TackleCredit(playerID: recovery.rusherID))
                XCTAssertNotNil(original)
                XCTAssertNil(solo.catchPursuit, "Only a held back can be reached first.")
                XCTAssertLessThanOrEqual(played.yards, solo.yards)
                XCTAssertEqual(played.screenBlock, solo.screenBlock)
            }
            _ = game.finish()
        }
        XCTAssertGreaterThan(backScreens, 0)
        XCTAssertGreaterThan(others, 0)
        XCTAssertGreaterThan(changed, 0)
        XCTAssertGreaterThan(escapesPastTheRelease, 0)
    }
    /// The front defender can only take a stop the original tackler actually made.
    func testOnlyAHeldBackCanBeTakenByTheFrontDefender() {
        let clubs = Career(seed: 64513).clubs
        let back = clubs[0].depth(at: .rb)[0], guardPlayer = clubs[0].depth(at: .og)[0]
        let force = clubs[1].depth(at: .cb)[0], pursuit = clubs[1].depth(at: .s)[0]
        var rusher = clubs[1].depth(at: .dt)[0]
        rusher.skills.awareness = 90
        rusher.skills.speed = 75
        var screen = ScreenPass(blocker: guardPlayer, force: force, pursuit: pursuit, kind: .back)
        screen.releasedFront = ScreenReleaseFront(rusher: rusher, availableCenter: nil, startingWidth: 2.6, left: false)
        let field = ThrowGeometry(depthBehindLine: 8, lateralDistance: 10, airYards: -4)
        var heldTaken = 0
        for seed in UInt64(1)...1024 {
            for yards in [6, 12, 25] {
                let held = ScreenPass.Run(yards: yards, tackler: force.id)
                let escaped = ScreenPass.Run(yards: yards, tackler: nil, beaten: force, firstContact: 2)
                let wrongDefender = ScreenPass.Run(yards: yards, tackler: pursuit.id)
                if screen.recovery(after: held, receiver: back, sealed: false, geometry: field, release: 2.9,
                                   flight: 0.45, seed: seed) != nil { heldTaken += 1 }
                XCTAssertNil(screen.recovery(after: escaped, receiver: back, sealed: false, geometry: field, release: 2.9,
                                             flight: 0.45, seed: seed))
                XCTAssertNil(screen.recovery(after: wrongDefender, receiver: back, sealed: false, geometry: field,
                                             release: 2.9, flight: 0.45, seed: seed))
            }
        }
        XCTAssertGreaterThan(heldTaken, 0)
    }
}
