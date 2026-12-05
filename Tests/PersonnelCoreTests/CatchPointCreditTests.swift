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
            guard supported.catchPointDefenderID == safety.id else { continue }
            tested += 1
            XCTAssertEqual(supported.target, single.target, "Seed \(seed)")
            XCTAssertEqual(supported.actionTime, single.actionTime, "Seed \(seed)")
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
        ]
        let more: [(home: Int, away: Int, seed: UInt64)] = (0..<1500).map { (n: Int) -> (home: Int, away: Int, seed: UInt64) in
            (home: n % 32, away: (n * 7 + 5) % 32, seed: 84_300_000 + UInt64(n))
        }
        let drives = filed + more
        // Engine changes move which snaps show each case, so keep reading drives until every case has appeared.
        let wantedExamples: Set<String> = ["arrival", "breakup", "interception", "original defender"]
        let wantedChanges: Set<String> = ["underneath", "downfield", "first read", "incomplete", "intercepted"]
        for drive in drives where drive.home != drive.away
            && (examples != wantedExamples || !wantedChanges.isSubset(of: changed) || !sawSupportChangeTheRun) {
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
            XCTAssertEqual(single.actionTime, pass.actionTime)
            XCTAssertEqual(single.pressureTime, pass.pressureTime)
            // Help at the catch point can decide whether an open deep receiver comes back for a short ball,
            // which moves the charted depth and the result together. Those snaps cannot isolate the help.
            if single.cameBackYards != pass.cameBackYards { continue }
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
        XCTAssertTrue(wantedChanges.isSubset(of: changed), "Found \(changed), expected \(wantedChanges)")
    }
    func testSafetyCanContestTheSameTargetOnASecondRead() throws {
        let clubs = Career(seed: 64_513).clubs
        var qb = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let receivers = clubs[0].depth(at: .wr)
        var first = try XCTUnwrap(receivers.first)
        var second = try XCTUnwrap(receivers.dropFirst().first)
        var marker = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        var safety = try XCTUnwrap(clubs[1].depth(at: .s).first)
        qb.skills.awareness = 94
        qb.style.patience = 0.95
        first.skills.technique = 42
        first.skills.speed = 53
        second.skills.technique = 84
        second.skills.speed = 82
        marker.skills.technique = 86
        safety.skills.awareness = 95
        safety.skills.speed = 94

        var single = PassMatchup(quarterback: qb, receiver: first, outlet: second,
                                 protection: 120, rush: 40, coverage: 87,
                                 attack: .spread, shell: .quarters, yardsToGoal: 65)
        single.duties = CoverageDuties(short: marker, deep: marker, outlet: marker)
        single.secondRoute = SecondRoute(receiver: second, defender: marker, deep: false)
        single.secondAlignment = .slot
        var supported = single
        let help = RouteSupport(defender: safety, acrossField: false)
        supported.routeSupport = RouteSupportAssignments(short: nil, deep: nil,
                                                        secondAfterShort: help, secondAfterDeep: help)

        var changed = 0
        for seed in UInt64(0)..<8_192 {
            let alone = Passing.resolve(single, seed: seed)
            guard alone.secondRead?.targeted == true, alone.result == .caught else { continue }
            let paired = Passing.resolve(supported, seed: seed)
            guard paired.catchPointDefenderID == safety.id, alone.result != paired.result else { continue }
            changed += 1
            XCTAssertEqual(paired.secondRead, alone.secondRead, "Seed \(seed)")
            XCTAssertEqual(paired.target, alone.target)
            XCTAssertEqual(paired.targetAirYards, alone.targetAirYards)
            XCTAssertEqual(paired.actionTime, alone.actionTime)
            XCTAssertEqual(paired.pressureTime, alone.pressureTime)
            XCTAssertTrue(paired.result == .intercepted ||
                          (paired.result == .incomplete && paired.breakupByID == safety.id && paired.breakupContact == .ball))
        }
        XCTAssertGreaterThan(changed, 0, "A safety must affect the contest on a targeted second read.")
    }

    func testArrivingSafetyUsesHisOwnTechniqueAndHandsOnAnAlreadyIncompleteThrow() throws {
        let clubs = Career(seed: 64513).clubs
        var game = try FootballGame(home: clubs[8], away: clubs[14], seed: 84123400,
                                    fourthQuarterSeconds: 78, homeDriveAt: 47, homeTimeouts: 1, homeDeficit: 6)
        var saved: (PassMatchup, UInt64)?
        game.observePass = { _, _, matchup, ball in saved = (matchup, ball) }
        let event = try XCTUnwrap(game.advance())
        let pass = try XCTUnwrap(event.pass)
        let (matchup, ball) = try XCTUnwrap(saved)
        let assignments = try XCTUnwrap(matchup.routeSupport)
        let deep = pass.target == .downfield
        let help = try XCTUnwrap(deep ? assignments.deep : assignments.short)
        XCTAssertEqual(event.targetDefender, 1446) // Brian Morgan marked Gregory Duncan.
        XCTAssertEqual(help.defender.id, 1451)     // Samir Duarte reached the ball.
        XCTAssertEqual(pass.targetAirYards, 12)
        XCTAssertEqual(pass.targetOpen, false)
        XCTAssertNotEqual(pass.secondRead?.targeted, true)
        var unassisted = matchup
        unassisted.routeSupport = nil
        XCTAssertEqual(Passing.resolve(unassisted, seed: ball).result, .incomplete)

        // Change only the players' ball skills, preserving the play, rush, release and arrival.
        for markerHands in [35.0, 95.0] {
            var contacts = [BreakupContact?]()
            for (technique, hands) in [(40.0, 35.0), (95.0, 35.0), (95.0, 95.0)] {
                var trial = matchup
                if deep { trial.duties?.deep.skills.hands = markerHands }
                else { trial.duties?.short.skills.hands = markerHands }
                var safety = help.defender
                safety.skills.technique = technique
                safety.skills.hands = hands
                let arrival = RouteSupport(defender: safety, acrossField: help.acrossField)
                trial.routeSupport = RouteSupportAssignments(
                    short: deep ? assignments.short : arrival, deep: deep ? arrival : assignments.deep,
                    secondAfterShort: assignments.secondAfterShort, secondAfterDeep: assignments.secondAfterDeep)
                let observed = Passing.resolve(trial, seed: ball)
                XCTAssertEqual(observed.targetOpen, false)
                XCTAssertEqual(observed.targetAirYards, pass.targetAirYards)
                XCTAssertEqual(observed.actionTime, pass.actionTime)
                XCTAssertEqual(observed.catchPointDefenderID, safety.id)
                XCTAssertEqual(observed.result, .incomplete)
                XCTAssertEqual(observed.breakupByID, observed.breakupContact == nil ? nil : safety.id)
                contacts.append(observed.breakupContact)
            }
            XCTAssertEqual(contacts, [nil, .receiver, .ball])
        }
    }

}
