import XCTest
@testable import PersonnelCore

final class CatchPointCreditTests: XCTestCase {
    func testSafetyHelpDoesNotPreventAReceiverFromAdjustingToTheSameUnderthrow() throws {
        let clubs = Career(seed: 39_067).clubs
        let qb = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        var receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        var marker = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        var safety = try XCTUnwrap(clubs[1].depth(at: .s).first)
        receiver.skills.awareness = 95
        receiver.skills.technique = 95
        marker.skills.speed = 55
        marker.skills.technique = 55
        safety.skills.speed = 95
        safety.skills.awareness = 95

        var alone = PassMatchup(quarterback: qb, receiver: receiver, outlet: receiver,
                                protection: 120, rush: 40, coverage: 55,
                                attack: .spread, shell: .quarters, yardsToGoal: 70)
        alone.duties = CoverageDuties(short: marker, deep: marker, outlet: marker)
        alone.primaryAlignment = .slot
        alone.verticalReadAdjustment = 1
        var helped = alone
        helped.routeSupport = RouteSupportAssignments(short: nil, deep: RouteSupport(defender: safety, acrossField: false),
                                                      secondAfterShort: nil, secondAfterDeep: nil)

        var tested = 0
        for seed: UInt64 in 0..<8_192 {
            let single = Passing.resolve(alone, seed: seed)
            guard single.result == .caught, let cameBack = single.cameBackYards else { continue }
            let supported = Passing.resolve(helped, seed: seed)
            // A quarterback can see the safety and change his read. Compare throws released on the same read.
            guard supported.target == single.target, supported.actionTime == single.actionTime,
                  supported.targetOpen == single.targetOpen, supported.catchPointDefenderID == safety.id else { continue }
            // A defender who directly plays the original target can end the throw before a receiver adjusts.
            if supported.cameBackYards == nil,
               supported.result == .intercepted || (supported.breakupByID == safety.id && supported.breakupContact == .ball) {
                continue
            }
            tested += 1
            XCTAssertEqual(supported.cameBackYards, cameBack, "Seed \(seed)")
            XCTAssertEqual(supported.targetAirYards, single.targetAirYards, "Seed \(seed)")
            if supported.result == .incomplete {
                XCTAssertEqual(supported.breakupByID, safety.id, "Seed \(seed)")
                XCTAssertEqual(supported.breakupContact, .ball, "Seed \(seed)")
            }
        }
        XCTAssertGreaterThan(tested, 0, "The sample must include a short ball with a safety at the catch point.")
    }

    func testTheNearSafetyCanPlayTheBallWhileTheOriginalReceiverAssignmentStaysVisible() throws {
        let clubs = Career(seed: 64513).clubs
        var examples = Set<String>()
        var sawSupportChangeTheRun = false
        var changed = Set<String>()
        // Filed first snaps from a fourth-quarter drive. They retain the original rush,
        // receivers and safety help regardless of what happened on earlier special-teams plays.
        let filed: [(home: Int, away: Int, seed: UInt64)] = [
            (9, 10, 84100209), (31, 2, 84100295), (4, 16, 84100556),
            (15, 22, 84102967), (6, 17, 84108206), (29, 4, 84112709), (29, 13, 84197477),
            (7, 19, 84100295), (6, 21, 84100390), (12, 6, 84110604),
            (16, 29, 84139760), (2, 7, 84100962), (30, 12, 84101278),
            (15, 14, 84311279), (26, 27, 84311578), (12, 25, 84409356), (1, 12, 84437473),
        ]
        let more: [(home: Int, away: Int, seed: UInt64)] = (0..<24000).map { (n: Int) -> (home: Int, away: Int, seed: UInt64) in
            (home: n % 32, away: (n * 7 + 5) % 32, seed: 84_300_000 + UInt64(n))
        }
        let drives = filed + more
        // Engine changes move which snaps show each case, so keep reading drives until every case has appeared.
        // A second read turned by the arriving help is rare, about one in 8,000 of these snaps, so two are filed (#321).
        let wantedExamples: Set<String> = ["arrival", "breakup", "interception", "original defender"]
        let wantedChanges: Set<String> = ["underneath", "downfield", "first read", "second read", "incomplete", "intercepted"]
        for drive in drives where drive.home != drive.away
            && (examples != wantedExamples || changed != wantedChanges || !sawSupportChangeTheRun) {
            var game = try FootballGame(home: clubs[drive.home], away: clubs[drive.away], seed: drive.seed,
                                        fourthQuarterSeconds: 78, homeDriveAt: 47, homeTimeouts: 1, homeDeficit: 6)
            var calls = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, index, matchup, draw in calls[index] = (matchup, draw) }
            let play = try XCTUnwrap(game.advance())
            let result = game.record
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
            XCTAssertEqual(single.pressureTime, pass.pressureTime)
            // The quarterback reads a deep safety who will reach the catch (#394), so without him he can throw
            // a different read at a different time. Those snaps cannot isolate help at the catch point.
            if single.actionTime != pass.actionTime { continue }
            // Help at the catch point can decide whether an open deep receiver comes back for a short ball,
            // which moves the charted depth and the result together. Those snaps cannot isolate the help.
            if single.cameBackYards != pass.cameBackYards { continue }
            // Nor can a snap on which the help changes whether the target is open before the catch.
            if single.targetOpen != pass.targetOpen { continue }
            if single.result == .incomplete && pass.result != .incomplete {
                // An arriving defender can also pick off a throw that would otherwise have fallen incomplete; it is
                // never turned into a catch.
                XCTAssertEqual(pass.result, .intercepted)
                continue
            }
            // The quarterback places the ball away from the defender at the catch point, so a helper who gets there
            // can tighten the window into a clean miss that nobody touches. That snap cannot isolate his play on the ball.
            if single.result == .caught && pass.result == .incomplete && pass.catchable == false && pass.breakupByID == nil
                && pass.catchPointDefenderID != nil && pass.catchPointDefenderID != play.targetDefender { continue }
            if single.result != pass.result {
                XCTAssertEqual(single.result, .caught)
                XCTAssertTrue(single.catchable == true)
                XCTAssertTrue(pass.result == .intercepted || (pass.result == .incomplete && pass.breakupContact == .ball))
                let depth = try XCTUnwrap(pass.targetAirYards)
                changed.insert(depth >= 20 ? "downfield" : "underneath")
                changed.insert(pass.secondRead?.targeted == true ? "second read" : "first read")
                changed.insert(pass.result.rawValue)
                XCTAssertEqual(single.secondRead?.targeted, pass.secondRead?.targeted)
                XCTAssertEqual(single.targetOpen, pass.targetOpen)
            }
            if pass.result == .caught, let air = pass.targetAirYards {
                let toGoal = 100 - play.spot
                for run in [single, pass] {
                    XCTAssertGreaterThanOrEqual(run.yards, min(air, toGoal))
                    XCTAssertLessThanOrEqual(run.yards, toGoal)
                }
                if single.yards != pass.yards { sawSupportChangeTheRun = true }
            } else if single.result == pass.result {
                XCTAssertEqual(single.yards, pass.yards)
            }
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
        XCTAssertEqual(examples, ["arrival", "breakup", "interception", "original defender"])
        XCTAssertTrue(sawSupportChangeTheRun)
        XCTAssertEqual(changed, ["underneath", "downfield", "first read", "second read", "incomplete", "intercepted"])
    }
    func testArrivingSafetyUsesHisOwnTechniqueAndHandsOnAnAlreadyIncompleteThrow() throws {
        // The same throw with only the players' ball skills changed, preserving the play, rush, release and arrival.
        func trial(_ matchup: PassMatchup, ball: UInt64, help: RouteSupport, deep: Bool, markerHands: Double,
                   technique: Double, hands: Double) -> PassEvidence? {
            guard let assignments = matchup.routeSupport else { return nil }
            var trial = matchup
            if deep { trial.duties?.deep.skills.hands = markerHands }
            else { trial.duties?.short.skills.hands = markerHands }
            var safety = help.defender
            safety.skills.technique = technique
            safety.skills.hands = hands
            // The throw counts its accuracy against the ball skills of the defender at the catch point (#320).
            // Give the passer the same edge over each safety, so the throw is placed as the found play was
            // charted and only the contest itself changes.
            trial.quarterback.skills.technique += Passing.ballSkill(safety) - Passing.openingCoverBallSkillEdge - 67
            let arrival = RouteSupport(defender: safety, acrossField: help.acrossField)
            trial.routeSupport = RouteSupportAssignments(
                short: deep ? assignments.short : arrival, deep: deep ? arrival : assignments.deep,
                secondAfterShort: assignments.secondAfterShort, secondAfterDeep: assignments.secondAfterDeep)
            return Passing.resolve(trial, seed: ball)
        }
        // Find a covered throw that a helping safety reached in time to play the ball, and that would have fallen
        // incomplete without him. Engine changes move which game shows it, not what it shows.
        let clubs = Career(seed: 64513).clubs
        var found: (event: PlayEvent, pass: PassEvidence, matchup: PassMatchup, ball: UInt64, help: RouteSupport)?
        // A helper reaching the ball with the full skill pattern is rare, so keep playing until one shows it.
        for index in 0..<8192 where found == nil {
            var game = try FootballGame(home: clubs[(8 + index) % 32], away: clubs[(14 + index) % 32], seed: 84123400 &+ UInt64(index))
            var saved: [Int: (PassMatchup, UInt64)] = [:]
            game.observePass = { _, id, matchup, ball in saved[id] = (matchup, ball) }
            for event in game.finish().events where found == nil {
            guard let pass = event.pass, let (matchup, ball) = saved[event.id],
                  let assignments = matchup.routeSupport, pass.targetOpen == false, pass.secondRead?.targeted != true,
                  pass.result == .incomplete, let air = pass.targetAirYards, air > 0,
                  let help = pass.target == .downfield ? assignments.deep : assignments.short,
                  pass.catchPointDefenderID == help.defender.id, help.defender.id != event.targetDefender else { continue }
            var unassisted = matchup
            unassisted.routeSupport = nil
            guard Passing.resolve(unassisted, seed: ball).result == .incomplete,
                  // His skill decides it: a weak-handed, poor-technique safety could not play the ball, a skilled one could.
                  trial(matchup, ball: ball, help: help, deep: pass.target == .downfield, markerHands: 35,
                        technique: 40, hands: 35)?.breakupContact == nil,
                  // and only good hands let a skilled one play the ball itself rather than the receiver.
                  trial(matchup, ball: ball, help: help, deep: pass.target == .downfield, markerHands: 35,
                        technique: 95, hands: 35)?.breakupContact == .receiver,
                  trial(matchup, ball: ball, help: help, deep: pass.target == .downfield, markerHands: 35,
                        technique: 95, hands: 95)?.breakupContact == .ball else { continue }
            found = (event, pass, matchup, ball, help)
            }
        }
        let (event, pass, matchup, ball, help) = try XCTUnwrap(found)
        let deep = pass.target == .downfield
        // The marker covered the receiver, and a different defender reached the ball.
        XCTAssertNotNil(event.targetDefender)
        XCTAssertNotEqual(help.defender.id, event.targetDefender)

        for markerHands in [35.0, 95.0] {
            var contacts = [BreakupContact?]()
            for (technique, hands) in [(40.0, 35.0), (95.0, 35.0), (95.0, 95.0)] {
                let observed = try XCTUnwrap(trial(matchup, ball: ball, help: help, deep: deep, markerHands: markerHands,
                                                   technique: technique, hands: hands))
                XCTAssertEqual(observed.targetOpen, false)
                XCTAssertEqual(observed.targetAirYards, pass.targetAirYards)
                XCTAssertEqual(observed.actionTime, pass.actionTime)
                XCTAssertEqual(observed.catchPointDefenderID, help.defender.id)
                XCTAssertEqual(observed.result, .incomplete)
                XCTAssertEqual(observed.breakupByID, observed.breakupContact == nil ? nil : help.defender.id)
                contacts.append(observed.breakupContact)
            }
            XCTAssertEqual(contacts, [nil, .receiver, .ball])
        }
    }
}
