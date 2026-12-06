import XCTest
@testable import PersonnelCore

final class ReceiverBracketTests: XCTestCase {
    func testPursuitStartsAtTheBracketDefendersCatchPosition() {
        let teams = Career(seed: 17073).clubs
        let receiver = teams[0].depth(at: .wr)[0], safety = teams[1].depth(at: .s)[0]
        let bracket = ReceiverBracket(receiver: receiver, safety: safety, cushion: 7.5, insideOffset: 2)
        let width = 13.0, air = 24, flight = 1.0, release = 2.2
        for seed in UInt64(0)..<24 {
            let right = bracket.pursuitAtCatch(airYards: air, catchWidth: width, sign: 1,
                                              release: release, flight: flight, seed: seed)
            let left = bracket.pursuitAtCatch(airYards: air, catchWidth: width, sign: -1,
                                             release: release, flight: flight, seed: seed)
            XCTAssertEqual(right.defender.id, safety.id)
            XCTAssertEqual(right.since, flight)
            XCTAssertEqual(hypot(right.width - width, right.depth - Double(air)),
                           bracket.distanceToRoute(airYards: air, release: release, flight: flight, seed: seed),
                           accuracy: 0.000_001)
            XCTAssertEqual(right.width, -left.width)
            XCTAssertEqual(right.lateralSpeed, -left.lateralSpeed)
            XCTAssertEqual(right.depth, left.depth)
            XCTAssertEqual(right.depthSpeed, left.depthSpeed)
        }
    }

    func testCoveredOutletCanBeDiscardedWhenAnotherDownRemains() {
        let teams = Career(seed: 7281).clubs
        let back = teams[0].depth(at: .rb)[0], receiver = teams[0].depth(at: .wr)[0]
        var passer = teams[0].depth(at: .qb)[0]
        passer.style = Tendencies(vertical: 0.95, risk: 0.04, patience: 0.80)
        passer.skills.awareness = 92
        let safety = teams[1].depth(at: .s)[0]
        var early = PassMatchup(quarterback: passer, receiver: receiver, outlet: back, protection: 65,
                               rush: 74, coverage: 83, attack: .spread, shell: .disguise, holdsOutlet: false)
        early.bracket = ReceiverBracket(receiver: back, safety: safety, cushion: 4, insideOffset: 1.5)
        var last = early
        last.finalPassingChance = true
        var recognized = 0
        for seed in UInt64(0)..<640 {
            let first = Passing.resolve(early, seed: seed), final = Passing.resolve(last, seed: seed)
            if first.bracket?.declinedOutlet == true {
                recognized += 1
                XCTAssertEqual(first.bracket?.receiverID, back.id)
                XCTAssertEqual(first.bracket?.safetyID, safety.id)
                XCTAssertEqual(first.result, .thrownAway)
                XCTAssertNil(first.target)
                XCTAssertNil(first.targetAirYards)
                XCTAssertEqual(final.target, .outlet)
            } else {
                XCTAssertEqual(first, final)
            }
        }
        XCTAssertGreaterThan(recognized, 0)
    }

    func testSafetyHasToReachTheRouteAndCanOnlyHelpOneReceiver() throws {
        let teams = Career(seed: 17073).clubs
        let end = teams[0].depth(at: .te)[0]
        let other = teams[0].depth(at: .wr)[0]
        let safety = teams[1].depth(at: .s)[0]
        let bracket = ReceiverBracket(receiver: end, safety: safety, cushion: 7.5, insideOffset: 2)
        var closed = 0, escaped = 0
        for seed in UInt64(0)..<160 {
            XCTAssertFalse(bracket.inThrowingLane(for: other, airYards: 8, readTime: 2.2, seed: seed))
            XCTAssertFalse(bracket.inThrowingLane(for: end, airYards: -3, readTime: 1.0, seed: seed))
            if bracket.inThrowingLane(for: end, airYards: 8, readTime: 2.2, seed: seed) { closed += 1 }
            else { escaped += 1 }
        }
        XCTAssertGreaterThan(closed, 0)
        XCTAssertGreaterThan(escaped, 0)
    }

    func testWeeklyPlayersAndAssignmentsConstrainTheDefensiveCall() throws {
        let clubs = Career(seed: 33781).clubs
        var called = 0, awayFromFirst = 0
        for index in 0..<9 {
            var game = try FootballGame(home: clubs[index], away: clubs[index + 15], seed: UInt64(78119 + index))
            game.observePass = { _, _, call, _ in
                guard let bracket = call.bracket, let duties = call.duties else { return }
                called += 1
                XCTAssertNotEqual(bracket.safety.id, call.blitz?.rusher.id)
                XCTAssertNotEqual(bracket.safety.id, duties.short.id)
                XCTAssertNotEqual(bracket.safety.id, duties.deep.id)
                XCTAssertNotEqual(bracket.safety.id, duties.outlet.id)
                XCTAssertNotEqual(bracket.safety.id, call.secondRoute?.defender.id)
                if call.receiver.id != bracket.receiver.id {
                    XCTAssertNotEqual(bracket.safety.id, call.routeSupport?.short?.defender.id)
                    XCTAssertNotEqual(bracket.safety.id, call.routeSupport?.deep?.defender.id)
                    awayFromFirst += 1
                }
            }
            _ = game.finish()
        }
        XCTAssertGreaterThan(called, 0)
        XCTAssertGreaterThan(awayFromFirst, 0)
    }

    func testSafetyClosingAtReleaseStillHasToBeatTheAssignedMarkerToTheCatch() {
        let teams = Career(seed: 17073).clubs
        let end = teams[0].depth(at: .te)[0], safety = teams[1].depth(at: .s)[0]
        let corner = teams[1].depth(at: .cb)[0]
        let inside = ReceiverBracket(receiver: end, safety: safety, cushion: 7, insideOffset: 2)
        let opposite = ReceiverBracket(receiver: end, safety: safety, cushion: 24, insideOffset: 20)
        let help = RouteSupport(defender: safety, acrossField: false)
        var first = 0, marker = 0
        for seed in UInt64(0)..<192 {
            func arriving(_ assignment: ReceiverBracket, lead: Double) -> Int? {
                FieldCatchPoint.arrival(receiver: end, defender: corner, support: help, shell: .quarters,
                    alignment: .attached, air: 7, goal: 42, vertical: false, lead: lead,
                    releaseTime: 2.0, travel: 0.63, seed: seed, bracket: assignment)?.defender.id
            }
            XCTAssertNotEqual(arriving(opposite, lead: 0.3), safety.id)
            if arriving(inside, lead: 0.3) == safety.id { first += 1 }
            if arriving(inside, lead: -0.65) == corner.id { marker += 1 }
        }
        XCTAssertGreaterThan(first, 0)
        XCTAssertGreaterThan(marker, 0)
    }

    func testSavedGameAttributesActionToTheSafetyWhoReachedTheTarget() throws {
        let clubs = Career(seed: 33912).clubs
        var interventions = 0, stayedWithMarker = 0
        for index in 0..<96 {
            let home = index % 32, away = (home + 13 + 2 * (index / 32)) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: UInt64(1894 + index))
            let book = game.finish()
            for event in book.events {
                guard let pass = event.pass, let help = pass.bracket, help.receiverID == event.targetID else { continue }
                XCTAssertTrue(event.defensiveUnit.contains(help.safetyID))
                if let assigned = event.targetDefender, pass.catchPointDefenderID == assigned { stayedWithMarker += 1 }
                guard pass.breakupByID == help.safetyID || (event.kind == .interception && event.defenderID == help.safetyID) else { continue }
                interventions += 1
                XCTAssertEqual(pass.catchPointDefenderID, help.safetyID)
                XCTAssertNotEqual(event.targetDefender, help.safetyID)
                let saved = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(event))
                XCTAssertEqual(saved, event)
                let film = saved.film(name: { String($0) })
                XCTAssertTrue(film.chart.contains { $0.label == "Safety help" && $0.value == "\(help.safetyID) on \(help.receiverID)" })
                XCTAssertTrue(film.credits.contains { ($0.label == "Breakup" || $0.label == "Interception") && $0.value == String(help.safetyID) } || event.points >= 6)
            }
        }
        XCTAssertGreaterThan(interventions, 0)
        XCTAssertGreaterThan(stayedWithMarker, 0)
    }
}
