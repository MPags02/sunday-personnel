import XCTest
@testable import PersonnelCore

final class RouteCatchRunTests: XCTestCase {
    /// The supporting safety who reaches a deep receiver's path before the marker meets him himself (#394).
    /// The marker no longer makes that stop, and no safety is left behind the play to chase. A safety who
    /// arrives only after the marker's contact, or a marker who met him at the catch, changes nothing.
    func testTheSafetyWhoArrivesFirstMeetsTheReceiver() {
        let clubs = Career(seed: 64511).clubs
        let receiver = clubs[0].depth(at: .wr)[0], safety = clubs[1].depth(at: .s)[0], marker = clubs[1].depth(at: .cb)[0]
        let support = RouteSupport(defender: safety, acrossField: false)
        var safetyFirst = 0, markerFirst = 0, unchanged = 0
        for seed in UInt64(1)...1024 {
            func run(_ meets: RouteCatchRun.Rally?) -> RouteCatchRun.Result {
                RouteCatchRun.resolve(receiver: receiver, defender: marker, support: support, air: 24, vertical: true, open: true,
                                      releaseLead: 0.3, yardsToGoal: 70, shell: .quarters, supportMeets: meets, seed: seed)
            }
            let early = run(RouteCatchRun.Rally(defender: safety, yards: 0)), plain = run(nil)
            let late = run(RouteCatchRun.Rally(defender: safety, yards: 40))
            if early.rallied?.id == safety.id {
                // Unless the marker met him at the catch, the safety is the one he meets.
                XCTAssertNotEqual(early.tackler, marker.id)
                XCTAssertNotEqual(early.pursuit?.beatenDefenderID, marker.id)
                XCTAssertNil(early.pursuit?.supportTacklerID)
                if early.tackler == safety.id { safetyFirst += 1 }
            } else {
                XCTAssertEqual(early.yards, plain.yards)
                XCTAssertEqual(early.tackler, plain.tackler)
            }
            if plain.tackler == marker.id { markerFirst += 1 }
            if late.yards == plain.yards && late.tackler == plain.tackler { unchanged += 1 }
        }
        XCTAssertGreaterThan(safetyFirst, 0)
        XCTAssertGreaterThan(markerFirst, 0)
        XCTAssertEqual(unchanged, 1024)
    }

    func testCoverageDefenderAndPursuitAngleAffectTheSameCatches() {
        let clubs = Career(seed: 64511).clubs
        let receiver = clubs[0].depth(at: .wr)[0], safety = clubs[1].depth(at: .s)[0]
        var defender = clubs[1].depth(at: .cb)[0]
        func runs(open: Bool, across: Bool) -> (yards: Int, beaten: Int) {
            var yards = 0, beaten = 0
            for seed in UInt64(1)...1024 {
                let result = RouteCatchRun.resolve(receiver: receiver, defender: defender, support: RouteSupport(defender: safety, acrossField: across),
                                                   air: 11, vertical: false, open: open, releaseLead: open ? 0.52 : 0,
                                                   yardsToGoal: 66, shell: .quarters, seed: seed)
                yards += result.yards
                beaten += result.pursuit?.beatenDefenderID == defender.id ? 1 : 0
            }
            return (yards, beaten)
        }
        defender.skills.technique = 45
        defender.skills.awareness = 50
        let weak = runs(open: true, across: false)
        let closed = runs(open: false, across: false)
        let farHelp = runs(open: true, across: true)
        XCTAssertGreaterThan(weak.yards, closed.yards)
        XCTAssertGreaterThan(farHelp.yards, weak.yards)
        defender.skills.technique = 90
        defender.skills.awareness = 85
        let strong = runs(open: true, across: false)
        XCTAssertLessThan(strong.yards, weak.yards)
        XCTAssertLessThan(strong.beaten, weak.beaten)
    }

    func testMarkerOutsideTheDeepCatchPointCanStillShapeTheRun() throws {
        let clubs = Career(seed: 64511).clubs
        var trailing = (catches: 0, yards: 0)
        var inFront = (catches: 0, yards: 0)
        // Formation changes can make the isolated in-front catch less common.
        for index in 0..<2400 where trailing.catches < 36 || inFront.catches < 24 {
            let home = index % clubs.count
            let away = (index + 5) % clubs.count
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 385_001 + UInt64(index))
            for snap in game.finish().events {
                guard snap.kind == .completion, let pass = snap.pass, pass.target == .downfield,
                      pass.catchPointDefenderID == nil, let air = pass.targetAirYards,
                      let leverage = pass.catchLeverage, 100 - snap.spot - air >= 10 else { continue }
                XCTAssertGreaterThanOrEqual(air, 30)
                XCTAssertNotNil(snap.targetDefender)
                let yards = snap.yards - air
                switch leverage {
                case .trailing:
                    trailing.catches += 1
                    trailing.yards += yards
                case .inFront:
                    inFront.catches += 1
                    inFront.yards += yards
                case .alongside:
                    break
                }
            }
        }
        XCTAssertGreaterThanOrEqual(trailing.catches, 36)
        XCTAssertGreaterThanOrEqual(inFront.catches, 24)
        XCTAssertGreaterThan(trailing.yards * inFront.catches, inFront.yards * trailing.catches)
    }

    func testGoalLineSafetyCanStopTheRunnerOrLoseTheAngle() throws {
        let clubs = Career(seed: 64511).clubs
        let receiver = clubs[0].depth(at: .wr)[0], defender = clubs[1].depth(at: .cb)[0], safety = clubs[1].depth(at: .s)[0]
        var stops = 0, scores = 0
        for seed in UInt64(1)...1024 {
            let result = RouteCatchRun.resolve(receiver: receiver, defender: defender,
                                               support: RouteSupport(defender: safety, acrossField: false), air: 5, vertical: false,
                                               open: true, releaseLead: 0.45, yardsToGoal: 8, shell: .quarters, seed: seed)
            XCTAssertTrue((0...3).contains(result.yards))
            if let stopped = result.pursuit?.supportTacklerID {
                XCTAssertEqual(stopped, safety.id)
                XCTAssertLessThan(result.yards, 3)
                stops += 1
            }
            if result.yards == 3 { scores += 1 }
        }
        XCTAssertGreaterThan(stops, 0)
        XCTAssertGreaterThan(scores, 0)
    }

    /// A play that the free underneath help changed: an open short route catch against zone, met first by
    /// one of the free underneath defenders, who then made the tackle or was the one beaten.
    static func checkRally(_ played: PassEvidence, credit: TackleCredit?, matchup: PassMatchup,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(played.result, .caught, file: file, line: line)
        XCTAssertNil(played.screen, file: file, line: line)
        XCTAssertNotEqual(played.target, .outlet, file: file, line: line)
        XCTAssertNotEqual(matchup.shell, .press, file: file, line: line)
        XCTAssertTrue((1..<RouteCatchRun.rallyDepth).contains(played.targetAirYards ?? 0), file: file, line: line)
        let free = Set(matchup.catchHelp?.pursuers.map(\.defender.id) ?? [])
        let first = played.catchPursuit?.beatenDefenderID ?? credit?.playerID
        XCTAssertTrue(first.map(free.contains) == true, "The first defender is a free underneath defender", file: file, line: line)
    }

    private func checkGainBeforeTheGoal(_ pass: PassEvidence, spot: Int) throws {
        let air = try XCTUnwrap(pass.targetAirYards)
        XCTAssertLessThan(air, 100 - spot)
        if pass.target == .outlet { return }
        if pass.backReadAlignment == .backfield && !pass.lookedDeep && pass.secondRead?.targeted != true { return }
        XCTAssertGreaterThan(air, 0)
    }

    func testOnlyAnOnFieldDefenderCanEarnCatchAndRunEvidence() throws {
        let career = Career(seed: 64511)
        var escaped = 0, pursuitStops = 0, screenEscapes = 0, restoredOne = false
        var targets = Set<String>()
        for seed in 1...32 {
            var game = try FootballGame(home: career.clubs[seed % 32], away: career.clubs[(seed + 1) % 32], seed: UInt64(seed))
            var assignments = [Int: PassMatchup]()
            game.observePass = { _, snap, matchup, _ in assignments[snap] = matchup }
            for event in game.finish().events {
                if let pass = event.pass, let depth = pass.targetAirYards, depth >= 100 - event.spot {
                    XCTAssertNil(pass.catchPursuit)
                }
                guard let pass = event.pass, let pursuit = pass.catchPursuit else { continue }
                XCTAssertEqual(event.kind, .completion)
                if pass.screen != nil {
                    // A screen escape names the screen's own first defender. ScreenFinisherTests checks who may chase.
                    let block = try XCTUnwrap(pass.screenBlock)
                    let beaten = try XCTUnwrap(pursuit.beatenDefenderID)
                    XCTAssertTrue(event.defensiveUnit.contains(beaten))
                    if block.sealed { XCTAssertNotEqual(beaten, block.defenderID) } else { XCTAssertEqual(beaten, block.defenderID) }
                    if let stopped = pursuit.supportTacklerID {
                        XCTAssertNotEqual(stopped, beaten)
                        XCTAssertNotEqual(stopped, block.defenderID)
                        XCTAssertTrue(event.defensiveUnit.contains(stopped))
                        XCTAssertLessThan(event.yards, 100 - event.spot)
                    }
                    screenEscapes += 1
                    continue
                }
                try checkGainBeforeTheGoal(pass, spot: event.spot)
                targets.insert(try XCTUnwrap(pass.target).rawValue)
                let chart = event.film(name: { "Player \($0)" }).chart
                if let beaten = pursuit.beatenDefenderID {
                    // The first defender is the one at the catch point or the marker, unless a free underneath
                    // defender rallied to an open short catch and got there first.
                    let caughtAt = try XCTUnwrap(pass.targetAirYards)
                    let rallied = assignments[event.id]?.catchHelp?.pursuers.contains { $0.defender.id == beaten } == true
                        && (1..<RouteCatchRun.rallyDepth).contains(caughtAt)
                    // The route's supporting safety meets him first when he reaches the receiver before the marker (#394).
                    let support = assignments[event.id]?.routeSupport
                    let safetyFirst = [support?.short, support?.deep, support?.secondAfterShort, support?.secondAfterDeep]
                        .contains { $0?.defender.id == beaten }
                    if !rallied && !safetyFirst { XCTAssertEqual(beaten, pass.catchPointDefenderID ?? event.targetDefender) }
                    XCTAssertTrue(event.defensiveUnit.contains(beaten))
                    XCTAssertTrue(chart.contains(FilmFact(label: "Missed tackle", value: "Player \(beaten)")))
                    escaped += 1
                }
                if let stopped = pursuit.supportTacklerID {
                    XCTAssertNotEqual(stopped, pass.catchPointDefenderID ?? event.targetDefender)
                    XCTAssertNotEqual(stopped, pass.blitz?.rusherID)
                    XCTAssertTrue(event.defensiveUnit.contains(stopped))
                    let backLeavingTheBackfield = pass.backReadAlignment == .backfield && !pass.lookedDeep && pass.secondRead?.targeted != true
                    if pass.target == .outlet || backLeavingTheBackfield {
                        let duties = try XCTUnwrap(assignments[event.id]?.duties)
                        let cover = try XCTUnwrap(event.targetDefender)
                        if let bracket = pass.bracket, bracket.receiverID == event.targetID,
                           pass.catchPointDefenderID == bracket.safetyID {
                            // The safety missed the first tackle. The original cover player is still in pursuit.
                            XCTAssertEqual(pursuit.beatenDefenderID, bracket.safetyID)
                            XCTAssertEqual(stopped, cover)
                        } else {
                            let helper = [duties.short, duties.outlet, duties.deep].first { $0.id != cover }
                            XCTAssertEqual(stopped, helper?.id)
                        }
                    } else {
                        XCTAssertNotEqual(stopped, event.runSupportID)
                    }
                    XCTAssertLessThan(event.yards, 100 - event.spot)
                    let finish = event.ranOutOfBounds == true ? "Pushed out by" : "Pursuit tackle"
                    if event.ranOutOfBounds == true { XCTAssertEqual(event.completionBoundary?.forcedBy, stopped) }
                    XCTAssertTrue(chart.contains(FilmFact(label: finish, value: "Player \(stopped)")))
                    pursuitStops += 1
                }
                if !restoredOne {
                    let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(event))
                    XCTAssertEqual(saved, event)
                    var legacy = event
                    legacy.pass?.catchPursuit = nil
                    let older = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(legacy))
                    XCTAssertNil(older.pass?.catchPursuit)
                    XCTAssertFalse(older.film(name: String.init).chart.contains { ["Missed tackle", "Pursuit tackle"].contains($0.label) })
                    restoredOne = true
                }
            }
        }
        XCTAssertGreaterThan(escaped, 0)
        XCTAssertGreaterThan(pursuitStops, 0)
        XCTAssertGreaterThan(screenEscapes, 0)
        XCTAssertTrue(targets.contains(PassTarget.outlet.rawValue))
        XCTAssertTrue(targets.contains(PassTarget.downfield.rawValue))
        XCTAssertTrue(restoredOne)
    }

    /// A free hook defender near an open short catch reaches the receiver before he has run far. One across
    /// the field, an excluded one and any catch past the short area leave the run to the marker.
    func testAFreeUnderneathDefenderRalliesOnlyToAnOpenShortCatch() throws {
        let clubs = Career(seed: 64511).clubs
        let receiver = clubs[0].depth(at: .wr)[0], marker = clubs[1].depth(at: .cb)[0]
        let hook = clubs[1].depth(at: .lb)[0], far = clubs[1].depth(at: .lb)[1]
        let near = ReceptionPursuer(defender: hook, width: 6, depth: 6)
        let across = ReceptionPursuer(defender: far, width: -30, depth: 5)
        let rally = try XCTUnwrap(RouteCatchRun.rally(receiver: receiver, pursuers: [across, near], excluded: [],
                                                       width: 9, air: 5, flight: 0.7))
        XCTAssertEqual(rally.defender.id, hook.id)
        XCTAssertLessThan(rally.yards, 6)
        // Every yard short of his meeting point is one the defender cannot yet reach.
        for yards in 0..<rally.yards {
            XCTAssertGreaterThan(near.distanceAtArrival(width: 9, depth: Double(5 + yards),
                flight: 0.7 + Double(yards) / max(3.0, OpenFieldChase.topSpeed(receiver) * 0.5)), 1)
        }
        XCTAssertNil(RouteCatchRun.rally(receiver: receiver, pursuers: [across], excluded: [], width: 9, air: 5, flight: 0.7))
        XCTAssertNil(RouteCatchRun.rally(receiver: receiver, pursuers: [near], excluded: [hook.id], width: 9, air: 5, flight: 0.7))
        XCTAssertNil(RouteCatchRun.rally(receiver: receiver, pursuers: [near], excluded: [], width: 9,
                                         air: RouteCatchRun.rallyDepth, flight: 0.7))

        func runs(air: Int, open: Bool, rally: RouteCatchRun.Rally?) -> [RouteCatchRun.Result] {
            (UInt64(1)...1024).map { seed in
                RouteCatchRun.resolve(receiver: receiver, defender: marker, support: nil, air: air, vertical: false, open: open,
                                      releaseLead: open ? 0.5 : 0, yardsToGoal: 70, shell: .disguise, rally: rally, seed: seed)
            }
        }
        let quick = RouteCatchRun.Rally(defender: hook, yards: 1)
        let alone = runs(air: 5, open: true, rally: nil), rallied = runs(air: 5, open: true, rally: quick)
        XCTAssertLessThan(rallied.map(\.yards).reduce(0, +), alone.map(\.yards).reduce(0, +))
        var metByHook = 0
        for (before, after) in zip(alone, rallied) {
            if let first = after.rallied {
                XCTAssertEqual(first.id, hook.id)
                // He meets the receiver where the marker would not yet have, and only a held receiver is his tackle.
                XCTAssertNotEqual(after.tackler, marker.id)
                XCTAssertNotEqual(after.pursuit?.beatenDefenderID, marker.id)
                if after.tackler == hook.id { XCTAssertEqual(after.yards, 1); metByHook += 1 }
            } else {
                XCTAssertEqual(after.yards, before.yards)
                XCTAssertEqual(after.tackler, before.tackler)
            }
        }
        XCTAssertGreaterThan(metByHook, 0)
        // A contested catch, or one past the short area, is untouched.
        for (air, open) in [(5, false), (RouteCatchRun.rallyDepth, true)] {
            XCTAssertEqual(runs(air: air, open: open, rally: quick).map { [$0.yards, $0.tackler ?? -1] },
                           runs(air: air, open: open, rally: nil).map { [$0.yards, $0.tackler ?? -1] })
        }
    }
}
