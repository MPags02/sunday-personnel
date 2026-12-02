import XCTest
@testable import PersonnelCore

final class RouteCatchRunTests: XCTestCase {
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
                    XCTAssertEqual(beaten, pass.catchPointDefenderID ?? event.targetDefender)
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
                    XCTAssertTrue(chart.contains(FilmFact(label: "Pursuit tackle", value: "Player \(stopped)")))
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
}
