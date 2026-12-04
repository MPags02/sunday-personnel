import XCTest
@testable import PersonnelCore

final class VerticalPlayCallTests: XCTestCase {
    func testCoordinatorQuarterbackAndActiveReceiverChangeShotOpportunities() throws {
        let clubs = Career(seed: 64511).clubs
        let passer = clubs[0].depth(at: .qb)[0], receiver = clubs[0].depth(at: .wr)[0], outlet = clubs[0].depth(at: .rb)[0]
        func opportunities(attack: Attack, split: ReceiverAlignment, qbTendency: Double, receiverTendency: Double) throws -> Int {
            var matchup = PassMatchup(quarterback: passer, receiver: receiver, outlet: outlet, protection: 70, rush: 70,
                                      coverage: 70, attack: attack, shell: .quarters, holdsOutlet: false)
            matchup.quarterback.style.vertical = qbTendency
            matchup.receiver.style.vertical = receiverTendency
            let call = try XCTUnwrap(VerticalPlayCall(down: 1, distance: 10, goal: 65, expedited: false, screen: false,
                                                      primary: split, secondary: .slot))
            return (1...2048).filter { call.offersPrimaryShot(matchup, seed: UInt64($0)) }.count
        }
        let outside = try opportunities(attack: .spread, split: .outside, qbTendency: 0.75, receiverTendency: 0.78)
        XCTAssertGreaterThan(outside, try opportunities(attack: .quick, split: .outside, qbTendency: 0.75, receiverTendency: 0.78))
        XCTAssertGreaterThan(outside, try opportunities(attack: .spread, split: .slot, qbTendency: 0.75, receiverTendency: 0.78))
        XCTAssertGreaterThan(outside, try opportunities(attack: .spread, split: .outside, qbTendency: 0.25, receiverTendency: 0.78))
        XCTAssertGreaterThan(outside, try opportunities(attack: .spread, split: .outside, qbTendency: 0.75, receiverTendency: 0.20))
        XCTAssertNil(VerticalPlayCall(down: 2, distance: 8, goal: 60, expedited: true, screen: false, primary: .outside, secondary: .slot))
        XCTAssertNil(VerticalPlayCall(down: 2, distance: 8, goal: 60, expedited: false, screen: true, primary: .outside, secondary: .slot))
        XCTAssertNil(VerticalPlayCall(down: 2, distance: 8, goal: 12, expedited: false, screen: false, primary: .outside, secondary: .slot))
        XCTAssertNil(VerticalPlayCall(down: 2, distance: 8, goal: 60, expedited: false, screen: false, primary: nil, secondary: nil))
    }

    func testTheActualFirstAndSecondReceiverUseTheSamePlannedBreakForTimeAndAir() throws {
        let clubs = Career(seed: 64511).clubs
        var first = 0, second = 0, rerouted = 0, olderFile = false
        var families = Set<VerticalPattern>()
        for seed in 1...48 {
            var game = try FootballGame(home: clubs[seed % 32], away: clubs[(seed + 1) % 32], seed: UInt64(seed))
            var draws = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, index, matchup, draw in draws[index] = (matchup, draw) }
            for play in game.finish().events {
                guard let pass = play.pass, let (matchup, draw) = draws[play.id], let call = matchup.verticalCall else { continue }
                if let family = pass.firstVerticalPattern {
                    let planned = try XCTUnwrap(call.landmark(for: matchup.receiver, at: call.primary, goal: matchup.yardsToGoal, seed: draw))
                    // A won route against a recognized pressure man look leaves on the win (#312).
                    let depth = ReceivingPlay.inboundsTarget(planned.depth, goal: matchup.yardsToGoal, seed: draw)
                    let timing = pass.separated ? ManCoverageShot.window(planned.window, matchup: matchup, depth: depth, seed: draw) : planned.window
                    XCTAssertEqual(pass.routeTime, timing, accuracy: 0.0001)
                    XCTAssertEqual(family, planned.pattern)
                    families.insert(family)
                    let facts = play.film(name: String.init).chart
                    XCTAssertTrue(facts.contains { $0.label == "First read" && $0.value.hasSuffix(family.rawValue) })
                    if pass.target == .downfield && pass.secondRead?.targeted != true {
                        // A receiver who came back for an underthrown ball (#200) files the shorter catch point.
                        XCTAssertEqual(pass.targetAirYards.map { $0 + (pass.cameBackYards ?? 0) }, planned.depth)
                        first += 1
                    } else if pass.target == .outlet || pass.result == .sacked {
                        rerouted += 1
                    }
                    if !olderFile {
                        var old = play
                        old.pass?.firstVerticalPattern = nil
                        old.pass?.secondRead?.verticalPattern = nil
                        let decoded = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(old))
                        XCTAssertNil(decoded.pass?.firstVerticalPattern)
                        XCTAssertTrue(decoded.film(name: String.init).chart.contains { $0.label == "First read" && $0.value == String(matchup.receiver.id) })
                        olderFile = true
                    }
                }
                if let read = pass.secondRead, read.targeted, let family = read.verticalPattern {
                    let route = try XCTUnwrap(matchup.secondRoute)
                    let planned = try XCTUnwrap(call.landmark(for: route.receiver, at: call.secondary, goal: matchup.yardsToGoal,
                                                              seed: draw ^ 0xc5723ba4853f6e24))
                    XCTAssertEqual(play.targetID, route.receiver.id)
                    XCTAssertEqual(read.defenderID, route.defender.id)
                    XCTAssertEqual(family, planned.pattern)
                    XCTAssertGreaterThanOrEqual(read.readyTime, planned.window)
                    XCTAssertEqual(pass.targetAirYards, planned.depth)
                    second += 1
                }
            }
            if first > 0 && second > 0 && rerouted > 0 && families.count == 3 && olderFile { break }
        }
        XCTAssertGreaterThan(first, 0)
        XCTAssertGreaterThan(second, 0)
        XCTAssertGreaterThan(rerouted, 0)
        XCTAssertEqual(families, [.go, .post, .corner])
        XCTAssertTrue(olderFile)
    }
}
