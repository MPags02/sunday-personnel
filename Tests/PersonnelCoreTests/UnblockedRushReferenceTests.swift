import XCTest
@testable import PersonnelCore

final class UnblockedRushReferenceTests: XCTestCase {
    private func freeBlitz(deep: Bool, first: Bool) -> PlayEvent {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 300, offenseID: 1, down: 3, toGo: 8, spot: 40, kind: .incompletion, yards: 0)
        play.offensiveUnit = Array(10...20)
        play.defensiveUnit = Array(100...110)
        play.passerID = 10
        play.coverage = .press
        play.extraBlocker = false
        var pass = PassEvidence(lookedDeep: deep, target: nil, routeTime: 2.4, pressureTime: 1.6, actionTime: 1.6,
                                separated: false, pressured: first, result: .thrownAway, yards: 0)
        pass.rushLane = .interior
        pass.blitz = BlitzChart(rusherID: 109, blockerID: nil, lane: .interior, rotationID: nil, helperPicksUp: false, arrivedFirst: first)
        pass.otherRush = RushAssignment(blockerID: 12, rusherID: 100)
        if first {
            pass.blitz?.displaced = RushAssignment(blockerID: 14, rusherID: 101)
            play.rusherID = 109
        } else {
            play.blockerID = 14
            play.rusherID = 101
        }
        play.pass = pass
        return play
    }

    func testAFreeBlitzerFilesTheUnblockedExpectation() throws {
        var game = GameRecord(homeID: 1, awayID: 2)
        game.append(freeBlitz(deep: false, first: true))
        game.append(freeBlitz(deep: true, first: false))
        let reference = try XCTUnwrap(game.players[109]?.film?.rushingReference)
        XCTAssertEqual(reference.sets, 2)
        XCTAssertEqual(reference.pressures, 1)
        XCTAssertEqual(reference.expected, 0.27 + 0.65, accuracy: 1e-9)
        // The blocked rushers on the same snaps keep the blocked-rusher table.
        let blocked = try XCTUnwrap(game.players[101]?.film?.rushingReference)
        XCTAssertEqual(blocked.expected, PressureReference(deep: false, helped: false, manPressure: true, pressured: false, lane: .interior).expected
                       + PressureReference(deep: true, helped: false, manPressure: true, pressured: false, lane: .interior).expected, accuracy: 1e-9)
    }

    func testUnblockedRushersMeetTheirOwnFirstPressureExpectation() throws {
        // One season's ratio swings by about 0.08 from league to league, and four leagues can sit together on one
        // side of the rate, so pool eight seasons.
        var sets = 0, first = 0, expected = 0.0
        for seed in UInt64(63047)...63054 {
            let league = Career(seed: seed)
            for fixture in league.schedule where fixture.week <= 18 {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: seed &* 1000 &+ UInt64(fixture.id))
                for event in game.finish().events {
                    guard let pass = event.pass, let blitz = pass.blitz, blitz.blockerID == nil, event.offensiveHolding == nil else { continue }
                    let arrived = event.chartedPressureRusherID == blitz.rusherID
                    sets += 1
                    first += arrived ? 1 : 0
                    expected += PressureReference(deep: pass.lookedDeep, helped: false, manPressure: true,
                                                  pressured: arrived, lane: blitz.lane, unblocked: true,
                                                  threeStep: PressureReference.threeStep(event, pass)).expected
                }
            }
        }
        XCTAssertGreaterThan(sets, 800)
        XCTAssertEqual(Double(first) / expected, 1, accuracy: 0.10)
    }

    /// #292: an underneath first read off a quick game's three-step drop (#256) leaves before most rushes
    /// arrive, so those sets carry their own measured rate. The league meets it on those sets, and the
    /// same calls from a full drop keep theirs.
    func testThreeStepDropsMeetTheirOwnFirstPressureRate() throws {
        var quick = (sets: 0, first: 0, expected: 0.0), full = (sets: 0, first: 0, expected: 0.0)
        // Six seasons still leave the three-step ratio about three points of sampling error from its band; play twelve.
        var freeFirst = (quick: 0, full: 0)
        for seed in UInt64(63047)...63058 {
            let league = Career(seed: seed)
            for fixture in league.schedule where fixture.week <= 18 {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: seed &* 1000 &+ UInt64(fixture.id))
                for event in game.finish().events {
                    guard let pass = event.pass, let lane = pass.rushLane, event.coverage != nil, !pass.lookedDeep,
                          pass.blitz == nil, event.offensiveHolding == nil, let helped = event.extraBlocker else { continue }
                    let threeStep = PressureReference.threeStep(event, pass)
                    if pass.pressured { if threeStep { freeFirst.quick += 1 } else { freeFirst.full += 1 } }
                    // Both rush assignments file a set, as the gamebook does; only one rusher can be first.
                    // The charts credit the first rusher within reach of the passer (#242).
                    let first = event.chartedPressureRusherID
                    // Both edge duels and both inside duels file a set (#20, #430); the far tackle and the second
                    // tackle's guard never have the back's help.
                    let far = pass.farEdge?.rusherID, second = pass.secondInterior?.rusherID
                    var lanes = [(lane, first != nil && first == event.rusherID, event.rusherID)]
                    if let other = pass.otherRush {
                        lanes.append((lane == .interior ? .edge : .interior, first == other.rusherID, other.rusherID))
                    }
                    if let trailing = pass.oppositeInterior { lanes.append((.interior, first == trailing.rusherID, trailing.rusherID)) }
                    if let trailing = pass.oppositeEdge { lanes.append((.edge, first == trailing.rusherID, trailing.rusherID)) }
                    for (rushLane, pressured, rusher) in lanes {
                        let reference = PressureReference(deep: false, helped: rusher != nil && (rusher == far || rusher == second) ? false : helped,
                                                          manPressure: false, pressured: pressured,
                                                          lane: rushLane, helpLane: pass.pickup?.lane ?? .edge, threeStep: threeStep)
                        if threeStep {
                            quick = (quick.sets + 1, quick.first + reference.pressures, quick.expected + reference.expected)
                        } else {
                            full = (full.sets + 1, full.first + reference.pressures, full.expected + reference.expected)
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(quick.sets, 5_000)
        XCTAssertGreaterThan(full.sets, 5_000)
        XCTAssertEqual(Double(quick.first) / quick.expected, 1, accuracy: 0.15)
        XCTAssertEqual(Double(full.first) / full.expected, 1, accuracy: 0.10)
        // A rusher comes free before a quick underneath throw well under half as often as on the same calls
        // from a full drop. The charts also count an engaged rusher within reach of a passer set 5 yards deep,
        // so a three-step drop no longer shows fewer charted pressures (#242).
        XCTAssertLessThan(Double(freeFirst.quick) / Double(quick.sets), 0.6 * Double(freeFirst.full) / Double(full.sets))
    }
}
