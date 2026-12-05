import XCTest
@testable import PersonnelCore

final class FarEdgeDuelTests: XCTestCase {
    private func matchup(farProtection: Double?) -> PassMatchup {
        let teams = Career(seed: 64513).clubs
        let offense = teams[0], defense = teams[1]
        var matchup = PassMatchup(quarterback: offense.depth(at: .qb)[0], receiver: offense.depth(at: .wr)[0],
                                  outlet: offense.depth(at: .rb)[0], protection: 70, rush: 70, coverage: 68,
                                  attack: .spread, shell: .quarters)
        matchup.rushPersonnel = (defense.depth(at: .edge)[0], defense.depth(at: .dt)[0])
        matchup.interiorRush = (70, 70)
        if let farProtection {
            matchup.farEdge = ProtectionDuel(lane: .edge, blocker: offense.depth(at: .ot)[1], rusher: defense.depth(at: .edge)[1],
                                             protection: farProtection, rush: 70)
        }
        return matchup
    }

    func testTheFarTackleDecidesHowOftenHisSideGetsHomeOnTheSameLooks() {
        func firstPressures(_ protection: Double?) -> (all: Int, far: Int) {
            let m = matchup(farProtection: protection)
            var all = 0, far = 0
            for seed in 0..<UInt64(4096) {
                let play = Passing.resolve(m, seed: seed &* 0x9e3779b97f4a7c15)
                guard play.pressured else { continue }
                all += 1
                if play.farEdgeLed == true && play.rushLane == .edge { far += 1 }
            }
            return (all, far)
        }
        let without = firstPressures(nil), weak = firstPressures(60), even = firstPressures(70), strong = firstPressures(80)
        XCTAssertEqual(without.far, 0)
        // The far duel only adds threats; the near clocks and their draws are untouched.
        XCTAssertGreaterThan(strong.all, without.all)
        XCTAssertGreaterThan(weak.far, even.far)
        XCTAssertGreaterThan(even.far, strong.far)
        XCTAssertGreaterThan(weak.all, even.all)
        XCTAssertGreaterThan(even.all, strong.all)
    }

    func testAPlayWithoutTheFarDuelResolvesAsBefore() {
        let m = matchup(farProtection: nil)
        for seed in 0..<UInt64(64) {
            let play = Passing.resolve(m, seed: seed)
            XCTAssertNil(play.farEdge)
            XCTAssertNil(play.farEdgeLed)
        }
    }

    func testBothEdgeDuelsAreChartedAndTheFarTackleIsNeverHelped() throws {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 89, offenseID: 1, down: 3, toGo: 8, spot: 50, kind: .incompletion, yards: 0)
        play.offensiveUnit = Array(10...20)
        play.defensiveUnit = Array(100...110)
        play.passerID = 10
        // The far edge (103 against tackle 16) beat the near edge (100 against tackle 12), who arrived before the throw.
        play.rusherID = 103
        play.defenderID = 103
        play.blockerID = 16
        play.extraBlocker = true
        play.coverage = .quarters
        var pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 2.2, pressureTime: 2.0,
                                actionTime: 2.4, separated: true, pressured: true, result: .incomplete, yards: 0)
        pass.rushLane = .edge
        pass.otherRush = RushAssignment(blockerID: 13, rusherID: 101)
        pass.farEdge = RushAssignment(blockerID: 16, rusherID: 103)
        pass.farEdgeLed = true
        pass.oppositeEdge = RushAssignment(blockerID: 12, rusherID: 100)
        pass.pickup = ProtectionPickup(playerID: 11, madeContact: true, boughtRelease: false, expectedContact: 60, lane: .edge)
        pass.pickup?.opponentID = 100
        pass.additionalPressures = [.init(rusherID: 100, arrival: 2.3)]
        play.pass = pass
        var game = GameRecord(homeID: 1, awayID: 2)
        game.chartsMultiplePressures = true
        game.append(play)
        XCTAssertEqual(play.additionalPressureParticipants.map(\.rusherID), [100])
        XCTAssertEqual(game.players[103]?.firstPressures, 1)
        XCTAssertEqual(game.players[100]?.pressures, 1)
        XCTAssertEqual(game.players[100]?.firstPressures, 0)
        for rusher in [100, 101, 103] { XCTAssertEqual(game.players[rusher]?.film?.rushOpportunities, 1, "\(rusher)") }
        for blocker in [12, 13, 16] { XCTAssertEqual(game.players[blocker]?.film?.passBlocks, 1, "\(blocker)") }
        XCTAssertEqual(game.players[16]?.film?.firstPressuresAllowed, 1)
        XCTAssertEqual(game.players[12]?.film?.pressuresAllowed, 1)
        XCTAssertEqual(game.players[16]?.film?.assignments?.soloSets, 1)
        XCTAssertEqual(game.players[16]?.film?.assignments?.aidedSets ?? 0, 0)
        XCTAssertEqual(game.players[12]?.film?.assignments?.aidedSets, 1)
    }

    func testTheFarTackleKeepsTheFarEdgeWhenABlitzComesOffThatEdge() throws {
        let clubs = Career(seed: 64513).clubs
        var offEdge = 0
        for index in 0..<48 {
            var game = try FootballGame(home: clubs[index % 32], away: clubs[(index + 11) % 32], seed: UInt64(52_000 + index))
            for event in game.finish().events {
                guard let pass = event.pass, let far = pass.farEdge, let blitz = pass.blitz else { continue }
                // The far tackle has the far edge on every dropback, so a slide to a blitzer is never his.
                XCTAssertNotEqual(blitz.blockerID, far.blockerID, "play \(event.id)")
                if blitz.lane == .edge, blitz.blockerID != nil { offEdge += 1 }
            }
        }
        XCTAssertGreaterThan(offEdge, 20)
    }
}
