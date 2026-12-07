import Foundation
import XCTest
@testable import PersonnelCore

final class ReceptionHelpTests: XCTestCase {
    /// Replays non-screen passes with and without the extra underneath defenders.
    /// Keep the receiving side fixed so the route marker and supporting safety run the same paths.
    func testHelpOnlyAddsASecondDefenderToAHeldReception() throws {
        let clubs = Career(seed: 64513).clubs
        var helpers = Set<String>(), assistedPlays = 0, rallies = 0
        for fixture in 0..<40 {
            let home = fixture % 32, away = (home + 1 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 73_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                // Screens draw help from their own pursuit, checked in ScreenTackleHelpTests.
                guard matchup.screen == nil else { return }
                var alone = matchup
                let free = matchup.catchHelp?.pursuers ?? []
                alone.catchHelp = matchup.catchHelp.map {
                    ReceptionHelpAssignments(pursuers: [], leftReceivers: $0.leftReceivers, backID: $0.backID)
                }
                var together: TackleCredit?, solo: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { together = $0 }
                let control = Passing.resolve(alone, seed: seed) { solo = $0 }
                if let helper = solo?.assistID {
                    // The control keeps the selected route's marker and safety assignments.
                    let support: RouteSupport?
                    let markerID: Int?
                    if control.secondRead?.targeted == true {
                        support = control.lookedDeep ? matchup.routeSupport?.secondAfterDeep : matchup.routeSupport?.secondAfterShort
                        markerID = control.secondRead?.defenderID
                    } else if control.target == .downfield {
                        support = matchup.routeSupport?.deep
                        markerID = matchup.duties?.deep.id
                    } else {
                        support = matchup.routeSupport?.short
                        markerID = matchup.duties?.short.id
                    }
                    XCTAssertEqual(control.result, .caught)
                    XCTAssertNotEqual(control.target, .outlet)
                    XCTAssertTrue(helper == markerID || helper == support?.defender.id,
                                  "Pass seed \(seed) credited \(helper) without the route marker or safety assignment.")
                }
                if played.result == .incomplete, played.catchable == false, played.breakupContact == .ball,
                   let defender = played.breakupByID, free.contains(where: { $0.defender.id == defender }),
                   control.breakupByID == nil {
                    // An underneath defender can touch an off-target throw without changing its outcome (#378).
                    var withoutCredit = played
                    withoutCredit.breakupByID = nil
                    withoutCredit.breakupContact = nil
                    XCTAssertEqual(withoutCredit, control)
                    XCTAssertNil(together)
                    XCTAssertNil(solo)
                    return
                }
                if played != control || together?.playerID != solo?.playerID {
                    if let help = matchup.catchHelp, let safety = played.catchPursuit?.supportTacklerID,
                       played.catchPursuit?.beatenDefenderID == nil,
                       control.yards == matchup.yardsToGoal, played.yards < control.yards {
                        // Near the goal, the supporting safety can finish the stop before the rallying defender is credited.
                        let assignments = matchup.routeSupport
                        let support: RouteSupport?
                        if played.secondRead?.targeted == true {
                            support = played.lookedDeep ? assignments?.secondAfterDeep : assignments?.secondAfterShort
                        } else {
                            support = played.target == .downfield ? assignments?.deep : assignments?.short
                        }
                        XCTAssertEqual(support?.defender.id, safety)
                        XCTAssertEqual(together?.playerID, safety)
                        XCTAssertNil(solo)
                        XCTAssertEqual(played.result, .caught)
                        XCTAssertEqual(control.result, .caught)
                        XCTAssertEqual(played.target, .underneath)
                        XCTAssertEqual(played.target, control.target)
                        XCTAssertEqual(played.targetOpen, true)
                        XCTAssertEqual(played.targetOpen, control.targetOpen)
                        XCTAssertEqual(played.targetAirYards, control.targetAirYards)
                        XCTAssertEqual(played.actionTime, control.actionTime)
                        let air = played.targetAirYards ?? 0
                        XCTAssertTrue((1..<RouteCatchRun.rallyDepth).contains(air))
                        XCTAssertLessThanOrEqual(matchup.yardsToGoal, 16)
                        XCTAssertTrue((1...7).contains(matchup.yardsToGoal - air))
                        XCTAssertTrue(free.contains { defender in
                            var oneRally = alone
                            oneRally.catchHelp = ReceptionHelpAssignments(pursuers: [defender],
                                leftReceivers: help.leftReceivers, backID: help.backID)
                            var credit: TackleCredit?
                            let replay = Passing.resolve(oneRally, seed: seed) { credit = $0 }
                            return replay == played && credit == together
                        }, "Restoring one free underneath defender must reproduce the safety's stop.")
                    } else {
                        RouteCatchRunTests.checkRally(played, credit: together, matchup: matchup)
                    }
                    rallies += 1
                    return
                }
                guard let helper = together?.assistID else { return }
                XCTAssertEqual(played.result, .caught)
                XCTAssertNil(played.screen)
                XCTAssertNil(played.catchPursuit)
                XCTAssertNotEqual(helper, together?.playerID)
                if matchup.catchHelp?.carrying.contains(where: { $0.defender.id == helper }) == true {
                    // An underneath defender carrying another receiver turns to the ball at the catch (#439).
                    XCTAssertNotEqual(helper, matchup.blitz?.rusher.id)
                    XCTAssertNotEqual(helper, matchup.duties?.deep.id)
                    XCTAssertFalse(matchup.catchHelp?.pursuers.contains { $0.defender.id == helper } == true)
                    helpers.insert("carrying another receiver")
                } else if matchup.catchHelp?.pursuers.contains(where: { $0.defender.id == helper }) == true {
                    let duties = try? XCTUnwrap(matchup.duties)
                    let busy = [duties?.short.id, duties?.deep.id, duties?.outlet.id, duties?.rotatingID,
                                matchup.secondRoute?.defender.id, matchup.blitz?.rusher.id, matchup.bracket?.safety.id]
                    XCTAssertFalse(busy.contains(helper))
                    XCTAssertNotEqual(matchup.shell, .press)
                    helpers.insert(played.target == .outlet ? "underneath on an outlet" : "underneath on a route")
                } else if [matchup.duties?.short.id, matchup.duties?.deep.id, matchup.secondRoute?.defender.id].contains(helper),
                          ![matchup.routeSupport?.short, matchup.routeSupport?.deep, matchup.routeSupport?.secondAfterShort,
                            matchup.routeSupport?.secondAfterDeep].contains(where: { $0?.defender.id == helper }) {
                    // The route's marker helps only when the supporting safety (#394) or a free underneath
                    // defender rallying to the catch reached the receiver first.
                    let support = [matchup.routeSupport?.short, matchup.routeSupport?.deep,
                                   matchup.routeSupport?.secondAfterShort, matchup.routeSupport?.secondAfterDeep]
                    let rallied = matchup.catchHelp?.pursuers.contains { $0.defender.id == together?.playerID } == true
                    XCTAssertTrue(rallied || support.contains { $0?.defender.id == together?.playerID })
                    XCTAssertNotEqual(played.target, .outlet)
                    helpers.insert("marker behind the safety")
                } else {
                    // The only other helper is the safety supporting an unbracketed route, intermediate or deep.
                    let support = [matchup.routeSupport?.short, matchup.routeSupport?.deep,
                                   matchup.routeSupport?.secondAfterShort, matchup.routeSupport?.secondAfterDeep]
                    XCTAssertTrue(support.contains { $0?.defender.id == helper })
                    XCTAssertNotEqual(played.target, .outlet)
                    helpers.insert((played.targetAirYards ?? 0) < 20 && played.target != .downfield ? "safety" : "deep safety")
                }
            }
            let book = game.finish()
            for play in book.events where play.kind == .completion {
                guard let credit = play.tackle, let helper = credit.assistID else { continue }
                assistedPlays += 1
                XCTAssertTrue(play.tackleEligible)
                XCTAssertTrue(play.defensiveUnit.contains(credit.playerID))
                XCTAssertTrue(play.defensiveUnit.contains(helper))
                let chart = play.film(name: { String($0) }).chart
                if try XCTUnwrap(credit.shared) {
                    XCTAssertEqual(chart.filter { $0.label == "Shared tackle" }.map(\.value), ["\(credit.playerID) and \(helper)"])
                    XCTAssertFalse(chart.contains { $0.label == "Tackle" || $0.label == "Tackle assist" })
                } else {
                    XCTAssertEqual(chart.filter { $0.label == "Tackle" }.map(\.value), [String(credit.playerID)])
                    XCTAssertEqual(chart.filter { $0.label == "Tackle assist" }.map(\.value), [String(helper)])
                }
            }
        }
        // Deep catches are checked on their own in DeepCatchHelpTests.
        XCTAssertEqual(helpers.subtracting(["deep safety", "marker behind the safety"]),
                       ["underneath on a route", "underneath on an outlet", "safety", "carrying another receiver"])
        XCTAssertGreaterThan(assistedPlays, 0)
        XCTAssertGreaterThan(rallies, 0, "Some open short catches are met first by a free underneath defender.")
    }

    /// The helper has to run to the held receiver before the receiver is down.
    func testOnlyADefenderWhoReachesTheHeldReceiverInTimeHelps() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let first = try XCTUnwrap(players.first { $0.position == .cb })
        let linebacker = try XCTUnwrap(players.first { $0.position == .lb })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 10, airYards: 8)
        func helps(_ pursuer: ReceptionPursuer, yards: Int, seed: UInt64) -> Int? {
            ReceptionHelpAssignments(pursuers: [pursuer], leftReceivers: [], backID: -1)
                .helper(receiver: receiver, primary: first, geometry: catchPoint, flight: 0.6, yardsAfterCatch: yards,
                        safety: nil, alignment: .outside, shell: .quarters, release: 2.4, seed: seed)?.id
        }
        let acrossTheField = ReceptionPursuer(defender: linebacker, width: -25, depth: 2)
        let nearby = ReceptionPursuer(defender: linebacker, width: 15, depth: 9)
        let holder = ReceptionPursuer(defender: first, width: 15, depth: 9)
        var reached = 0
        for seed in UInt64(0)..<400 {
            for yards in 1...8 {
                XCTAssertNil(helps(acrossTheField, yards: yards, seed: seed))
                XCTAssertNil(helps(holder, yards: yards, seed: seed), "The first tackler cannot assist himself.")
                if helps(nearby, yards: yards, seed: seed) == linebacker.id { reached += 1 }
            }
            // A receiver stopped where he caught it is not driven anywhere for help to join.
            XCTAssertNil(helps(nearby, yards: 0, seed: seed))
        }
        XCTAssertGreaterThan(reached, 0)
        XCTAssertLessThan(reached, 400 * 8)
    }

    /// The hold follows the contact (#394). A receiver met at speed, squarely, by a tackler running into him
    /// is taken over sooner than one wrapped slowly from the side, and no contact makes a hold longer.
    func testAContactThatTakesTheReceiverOverEndsTheHoldSooner() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        let receivers = Array(players.filter { $0.position == .wr }.prefix(6))
        let tacklers = Array(players.filter { $0.position == .cb || $0.position == .s }.prefix(6))
        let hard = ReceptionHelpAssignments.HeldContact(pace: 6.5, square: 0.9, closing: 7.0)
        let soft = ReceptionHelpAssignments.HeldContact(pace: 0, square: 0.5, closing: 0.5)
        var hardHold = 0.0, softHold = 0.0, shorter = 0, holds = 0
        for receiver in receivers {
            for tackler in tacklers {
                for seed in UInt64(0)..<60 {
                    func hold(_ contact: ReceptionHelpAssignments.HeldContact?) -> Double? {
                        var path = RandomSource(seed: seed)
                        return ReceptionHelpAssignments.held(receiver: receiver, primary: tackler, flight: 1.0, yardsAfterCatch: 8,
                                                             catchPace: nil, contact: contact, clean: true, path: &path)?.drive.untilDown
                    }
                    guard let wrestle = hold(nil) else { continue }
                    if let hardTime = hold(hard) {
                        XCTAssertLessThanOrEqual(hardTime, wrestle + 1e-9)
                        if hardTime < wrestle - 0.05 { shorter += 1 }
                        hardHold += hardTime
                    }
                    if let softTime = hold(soft) { XCTAssertLessThanOrEqual(softTime, wrestle + 1e-9); softHold += softTime }
                    holds += 1
                }
            }
        }
        XCTAssertGreaterThan(holds, 1000)
        XCTAssertGreaterThan(shorter, holds / 2, "A hard square hit at speed usually ends the hold before the wrestle would.")
        XCTAssertLessThan(hardHold, softHold * 0.75)
    }

    /// Only a clean wrap takes the receiver over (#394). One that leaves him on his feet is the ordinary wrestle,
    /// and a better tackler against a weaker runner wraps cleanly more often.
    func testOnlyACleanWrapTakesTheReceiverOver() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        let receivers = players.filter { $0.position == .wr }
        let tacklers = players.filter { $0.position == .cb || $0.position == .s || $0.position == .lb }
        let hard = ReceptionHelpAssignments.HeldContact(pace: 6.5, square: 0.9, closing: 7.0)
        for receiver in receivers.prefix(4) {
            for tackler in tacklers.prefix(4) {
                for seed in UInt64(0)..<40 {
                    func hold(_ contact: ReceptionHelpAssignments.HeldContact?, clean: Bool) -> Double? {
                        var path = RandomSource(seed: seed)
                        return ReceptionHelpAssignments.held(receiver: receiver, primary: tackler, flight: 1.0, yardsAfterCatch: 8,
                                                             catchPace: hard.pace, contact: contact, clean: clean, path: &path)?.drive.untilDown
                    }
                    XCTAssertEqual(hold(hard, clean: false), hold(nil, clean: false), "A wrap that is not clean is the wrestle.")
                }
            }
        }
        func quality(_ tackler: Athlete) -> Double { RouteCatchRun.tackling(tackler) }
        let best = try XCTUnwrap(tacklers.max { quality($0) < quality($1) })
        let worst = try XCTUnwrap(tacklers.min { quality($0) < quality($1) })
        let receiver = try XCTUnwrap(receivers.first)
        XCTAssertGreaterThan(RouteCatchRun.cleanWrap(receiver: receiver, tackler: best), RouteCatchRun.cleanWrap(receiver: receiver, tackler: worst))
    }

    /// A defender carrying another receiver in the short area turns to the ball at the catch and can join a held
    /// short catch (#439). He starts only at the catch, so he cannot get there as soon as a free zone defender.
    func testADefenderCarryingAnotherReceiverCanJoinAShortCatch() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let first = try XCTUnwrap(players.first { $0.position == .cb })
        let linebacker = try XCTUnwrap(players.first { $0.position == .lb })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 6, airYards: 5)
        func helps(_ help: ReceptionHelpAssignments, yards: Int, seed: UInt64) -> Bool {
            help.helper(receiver: receiver, primary: first, geometry: catchPoint, flight: 0.5, yardsAfterCatch: yards,
                        safety: nil, alignment: .outside, shell: .press, release: 2.2, seed: seed)?.id == linebacker.id
        }
        var carried = 0, free = 0
        for seed in UInt64(0)..<300 {
            for yards in 1...6 {
                let nearby = ReceptionPursuer(defender: linebacker, width: 6 + Double(seed % 4) * 2.5, depth: 5 + Double(seed % 3) * 2)
                XCTAssertFalse(helps(ReceptionHelpAssignments(pursuers: [], leftReceivers: [], backID: -1), yards: yards, seed: seed))
                if helps(ReceptionHelpAssignments(pursuers: [], leftReceivers: [], backID: -1, carrying: [nearby]), yards: yards, seed: seed) { carried += 1 }
                if helps(ReceptionHelpAssignments(pursuers: [nearby], leftReceivers: [], backID: -1), yards: yards, seed: seed) { free += 1 }
            }
        }
        XCTAssertGreaterThan(carried, 0)
        XCTAssertLessThan(carried, free, "Turning at the catch costs him time a free zone defender has.")
    }

    /// The safety's landmark used after the catch is the same one that decided the catch point.
    func testTheSafetyLandmarkMatchesTheCatchPointWindow() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        var compared = 0
        for seed in UInt64(0)..<300 {
            let support = RouteSupport(defender: safety, acrossField: seed % 3 == 0)
            let air = 10 + Int(seed % 9)
            guard let arrival = FieldCatchPoint.arrival(receiver: receiver, defender: corner, support: support, shell: .quarters,
                                                        alignment: .slot, air: air, goal: 60, vertical: false, lead: 0.8,
                                                        releaseTime: 2.3, travel: 0.7, seed: seed),
                  arrival.defender.id == safety.id else { continue }
            let landmark = FieldCatchPoint.highSupport(support, alignment: .slot, shell: .quarters, release: 2.3, seed: seed)
            XCTAssertEqual(landmark.distanceAtArrival(width: 0, depth: Double(air), flight: 0.7), arrival.distance)
            compared += 1
        }
        XCTAssertGreaterThan(compared, 0)
    }

    /// During the flight the helping safety drives at the catch point, as he does in the contest for the ball.
    /// He is never nearer it than that contest measured, and once there he settles on it.
    func testTheHelpingSafetyDrivesAtTheCatchPointDuringTheFlight() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        let safeties = players.filter { $0.position == .s }.prefix(12)
        var settled = 0, moving = 0
        for (index, safety) in safeties.enumerated() {
            for seed in UInt64(0)..<250 {
                let support = RouteSupport(defender: safety, acrossField: seed % 3 == 0)
                let air = 5 + Int(seed % 15)
                let travel = 0.35 + Double(seed % 7) * 0.1
                let landmark = FieldCatchPoint.highSupport(support, alignment: index % 2 == 0 ? .slot : .outside, shell: .quarters,
                                                           release: 2.3, seed: seed &+ UInt64(index) * 1000)
                let driven = landmark.drivenToward(width: 0, depth: Double(air), flight: travel)
                let left = hypot(driven.width, driven.depth - Double(air))
                let contest = landmark.distanceAtArrival(width: 0, depth: Double(air), flight: travel)
                XCTAssertGreaterThanOrEqual(left + 0.25, contest, "seed \(seed)")
                XCTAssertEqual(driven.since, travel)
                if left < 0.5 {
                    settled += 1
                    XCTAssertEqual(hypot(driven.lateralSpeed, driven.depthSpeed), 0, "He settles at the spot.")
                } else {
                    moving += 1
                }
            }
        }
        XCTAssertGreaterThan(settled, 0)
        XCTAssertGreaterThan(moving, settled)
    }

    /// Near the goal line the helping safety starts no deeper than the end line, as he does at the catch point.
    func testTheHelpingSafetyStartsInsideTheEndLine() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        var capped = 0
        for seed in UInt64(0)..<400 {
            for goal in [4, 8, 14, 30] {
                let support = RouteSupport(defender: safety, acrossField: seed % 2 == 0)
                let landmark = ReceptionHelpAssignments.safetyLandmark(support, catchWidth: 9, sign: seed % 3 == 0 ? -1 : 1,
                    alignment: .slot, shell: .quarters, release: 3.2, seed: seed, yardsToGoal: goal)
                XCTAssertLessThanOrEqual(landmark.depth, Double(goal + 10))
                let uncapped = ReceptionHelpAssignments.safetyLandmark(support, catchWidth: 9, sign: 1, alignment: .slot,
                    shell: .quarters, release: 3.2, seed: seed, yardsToGoal: nil)
                if uncapped.depth > Double(goal + 10) {
                    capped += 1
                    XCTAssertEqual(landmark.depthSpeed, 0, "He has stopped retreating at the end line.")
                }
            }
        }
        XCTAssertGreaterThan(capped, 0)
    }
}
