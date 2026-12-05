import XCTest
@testable import PersonnelCore

final class ConversionRouteTests: XCTestCase {
    func testBreakingForADeeperMarkerTakesTimeAndDoesNotGuaranteeTheSticks() {
        let receiver = Career(seed: 9191).clubs[0].depth(at: .wr)[0]
        var shortOfMarker = 0, beyondMarker = 0, paired = 0
        for seed in UInt64(0)..<200 {
            guard let short = ReceivingPlay.breakAtMarker(receiver: receiver, distance: 7, goal: 45, attack: .spread, seed: seed),
                  let long = ReceivingPlay.breakAtMarker(receiver: receiver, distance: 12, goal: 45, attack: .spread, seed: seed) else { continue }
            paired += 1
            XCTAssertGreaterThan(long.ready, short.ready)
            shortOfMarker += short.depth < 7 ? 1 : 0
            beyondMarker += short.depth >= 7 ? 1 : 0
        }
        XCTAssertGreaterThan(paired, 70)
        XCTAssertGreaterThan(shortOfMarker, 0)
        XCTAssertGreaterThan(beyondMarker, shortOfMarker)
    }

    func testQuarterbackAnticipatesTheActualReceiverBreakAndCanMoveOffIt() throws {
        let clubs = Career(seed: 9191).clubs
        var targeted = false, movedOff = false, anticipated = false, restored = false
        for seed in 1...16 {
            var game = try FootballGame(home: clubs[seed], away: clubs[seed + 1], seed: UInt64(seed))
            var draws = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, snap, matchup, draw in draws[snap] = (matchup, draw) }
            for play in game.finish().events {
                guard let pass = play.pass, let depth = pass.firstBreakAtMarker else { continue }
                let (matchup, draw) = try XCTUnwrap(draws[play.id])
                XCTAssertEqual(play.firstReadID, matchup.receiver.id)
                XCTAssertTrue(play.offensiveUnit.contains(matchup.receiver.id))
                XCTAssertTrue([.wr, .te].contains(matchup.receiver.position))
                XCTAssertGreaterThanOrEqual(play.down, 3)
                XCTAssertGreaterThanOrEqual(play.toGo, 3)
                XCTAssertNil(pass.screen)
                if play.targetID == matchup.receiver.id, pass.target == .underneath, pass.secondRead?.targeted != true {
                    XCTAssertEqual(pass.targetAirYards, depth)
                    targeted = true
                }
                if pass.target == .outlet || pass.secondRead?.targeted == true || pass.result == .sacked { movedOff = true }

                var veteran = matchup, novice = matchup
                veteran.quarterback.skills.awareness = 92
                novice.quarterback.skills.awareness = 52
                let early = Passing.resolve(veteran, seed: draw), late = Passing.resolve(novice, seed: draw)
                // A passer who reads a free rusher can break the route off into a hot throw (#28), which has no
                // marker to anticipate. Compare only snaps where both passers run the conversion route.
                if early.hotAnswer != true && late.hotAnswer != true {
                    XCTAssertEqual(early.firstBreakAtMarker, depth)
                    XCTAssertEqual(late.firstBreakAtMarker, depth)
                    XCTAssertLessThanOrEqual(early.routeTime, late.routeTime)
                    anticipated = anticipated || late.routeTime - early.routeTime > 0.05
                }
                if !restored {
                    let decoded = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play))
                    let first = try XCTUnwrap(decoded.film(name: String.init).chart.first { $0.label == "First read" })
                    XCTAssertEqual(first.value, "\(matchup.receiver.id) · Break at \(depth) yd")
                    var old = play
                    old.pass?.firstBreakAtMarker = nil
                    let prior = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(old))
                    XCTAssertNil(prior.pass?.firstBreakAtMarker)
                    XCTAssertTrue(prior.film(name: String.init).chart.contains { $0.label == "First read" && $0.value == String(matchup.receiver.id) })
                    restored = true
                }
            }
            if targeted && movedOff && anticipated && restored { break }
        }
        XCTAssertTrue(targeted)
        XCTAssertTrue(movedOff)
        XCTAssertTrue(anticipated)
        XCTAssertTrue(restored)
    }
}
