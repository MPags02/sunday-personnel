import XCTest
@testable import PersonnelCore

final class FarInteriorDuelTests: XCTestCase {
    func testOppositeGuardChangesWhoReachesThePasserOnTheSamePlays() {
        let clubs = Career(seed: 32730).clubs
        let offense = clubs[0], defense = clubs[1]
        let farTackle = defense.depth(at: .dt)[1]
        var matchup = PassMatchup(quarterback: offense.depth(at: .qb)[0], receiver: offense.depth(at: .wr)[0],
                                  outlet: offense.depth(at: .rb)[0], protection: 75, rush: 70, coverage: 68,
                                  attack: .spread, shell: .quarters)
        matchup.rushPersonnel = (defense.depth(at: .edge)[0], defense.depth(at: .dt)[0])
        matchup.interiorRush = (75, 70)
        matchup.farEdge = ProtectionDuel(lane: .edge, blocker: offense.depth(at: .ot)[1], rusher: defense.depth(at: .edge)[1],
                                         protection: 75, rush: 70)

        func firstPressures(_ guardProtection: Double) -> Int {
            var attempt = matchup
            attempt.farInterior = ProtectionDuel(lane: .interior, blocker: offense.depth(at: .og)[1], rusher: farTackle,
                                                protection: guardProtection, rush: 75)
            var count = 0
            for index in 1...512 {
                let pass = Passing.resolve(attempt, seed: UInt64(index) &* 0x9e3779b97f4a7c15)
                if pass.chartedPressure && pass.proximity?.rusherID == farTackle.id { count += 1 }
            }
            return count
        }

        XCTAssertGreaterThan(firstPressures(55), firstPressures(85))
        XCTAssertGreaterThan(firstPressures(85), 0)
    }

    func testBothInsideAssignmentsHaveOneStatLineWithOrWithoutABlitz() throws {
        let clubs = Career(seed: 32730).clubs
        var ordinary = 0, withBlitz = 0, firstPressures = 0, joinedPressures = 0, farHelp = 0, screens = 0
        for index in 0..<32 {
            var game = try FootballGame(home: clubs[index], away: clubs[(index + 9) % 32], seed: UInt64(43000 + index))
            for event in game.finish().events {
                guard let pass = event.pass, event.kind == .completion || event.kind == .incompletion ||
                      event.kind == .interception || event.kind == .sack else { continue }
                if pass.screen != nil {
                    XCTAssertNil(pass.farInterior)
                    XCTAssertNil(pass.oppositeInterior)
                    screens += 1
                    continue
                }

                let far = try XCTUnwrap(pass.farInterior)
                let trailing = try XCTUnwrap(pass.oppositeInterior)
                let primary: RushAssignment? = event.blockerID.flatMap { blocker in
                    event.rusherID.map { RushAssignment(blockerID: blocker, rusherID: $0) }
                }
                let front = [pass.otherRush, pass.oppositeEdge, pass.oppositeInterior, pass.blitz?.displaced, primary].compactMap { $0 }
                XCTAssertTrue(front.contains(far))
                XCTAssertEqual(front.filter { $0.rusherID == far.rusherID }.count, 1)
                XCTAssertTrue(event.defensiveUnit.contains(far.rusherID))
                XCTAssertTrue(event.offensiveUnit.dropFirst(2).prefix(5).contains(far.blockerID))
                if pass.blitz == nil {
                    ordinary += 1
                    XCTAssertEqual(Set(front.map(\.rusherID)).count, 4)
                    XCTAssertEqual(Set(front.map(\.blockerID)).count, 4)
                } else {
                    withBlitz += 1
                    XCTAssertNotEqual(pass.blitz?.blockerID, far.blockerID)
                }

                if pass.interiorSupport?.rusherID == far.rusherID { farHelp += 1 }
                var snap = GameRecord(homeID: 0, awayID: 1)
                snap.chartsMultiplePressures = true
                snap.append(event)
                XCTAssertEqual(snap.players[far.rusherID]?.film?.rushOpportunities, 1)
                XCTAssertEqual(snap.players[far.blockerID]?.film?.passBlocks, 1)
                XCTAssertEqual(snap.players[trailing.rusherID]?.film?.rushOpportunities, 1)
                if event.chartedPressureRusherID == far.rusherID {
                    XCTAssertEqual(event.chartedPressureDuel?.blockerID, far.blockerID)
                    XCTAssertEqual(snap.players[far.rusherID]?.firstPressures, 1)
                    XCTAssertEqual(snap.players[far.blockerID]?.film?.firstPressuresAllowed, 1)
                    firstPressures += 1
                } else if event.additionalPressureParticipants.contains(where: { $0.rusherID == far.rusherID }) {
                    XCTAssertEqual(snap.players[far.rusherID]?.pressures, 1)
                    XCTAssertEqual(snap.players[far.rusherID]?.firstPressures, 0)
                    XCTAssertEqual(snap.players[far.blockerID]?.film?.pressuresAllowed, 1)
                    joinedPressures += 1
                }

                if ordinary == 1 && pass.blitz == nil {
                    let encoded = try JSONEncoder().encode(event)
                    let reopened = try JSONDecoder().decode(PlayEvent.self, from: encoded)
                    XCTAssertEqual(reopened.pass?.farInterior, far)
                    XCTAssertEqual(reopened.pass?.oppositeInterior, trailing)
                    var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
                    var past = try XCTUnwrap(legacy["pass"] as? [String: Any])
                    for field in ["farInterior", "farInteriorLed", "oppositeInterior"] {
                        past.removeValue(forKey: field)
                    }
                    legacy["pass"] = past
                    let older = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: legacy))
                    XCTAssertNil(older.pass?.farInterior)
                }
            }
        }

        for observed in [ordinary, withBlitz, firstPressures, joinedPressures, farHelp, screens] {
            XCTAssertGreaterThan(observed, 0)
        }
    }
}
