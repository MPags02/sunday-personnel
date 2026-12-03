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
        XCTAssertEqual(reference.expected, 0.17 + 0.63, accuracy: 1e-9)
        // The blocked rushers on the same snaps keep the blocked-rusher table.
        let blocked = try XCTUnwrap(game.players[101]?.film?.rushingReference)
        XCTAssertEqual(blocked.expected, PressureReference(deep: false, helped: false, manPressure: true, pressured: false, lane: .interior).expected
                       + PressureReference(deep: true, helped: false, manPressure: true, pressured: false, lane: .interior).expected, accuracy: 1e-9)
    }

    func testUnblockedRushersMeetTheirOwnFirstPressureExpectation() throws {
        // One season's ratio swings by about 0.065 from league to league, so pool four seasons.
        var sets = 0, first = 0, expected = 0.0
        for seed in UInt64(63047)...63050 {
            let league = Career(seed: seed)
            for fixture in league.schedule where fixture.week <= 18 {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: seed &* 1000 &+ UInt64(fixture.id))
                for event in game.finish().events {
                    guard let pass = event.pass, let blitz = pass.blitz, blitz.blockerID == nil, event.offensiveHolding == nil else { continue }
                    let arrived = blitz.arrivedFirst && pass.pressured
                    sets += 1
                    first += arrived ? 1 : 0
                    expected += PressureReference(deep: pass.lookedDeep, helped: false, manPressure: event.coverage == .press,
                                                  pressured: arrived, lane: blitz.lane, unblocked: true).expected
                }
            }
        }
        XCTAssertGreaterThan(sets, 800)
        XCTAssertEqual(Double(first) / expected, 1, accuracy: 0.10)
    }
}
