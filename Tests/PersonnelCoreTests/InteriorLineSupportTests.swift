import XCTest
@testable import PersonnelCore

final class InteriorLineSupportTests: XCTestCase {
    private func formed(_ left: Bool) throws -> Formation {
        let clubs = Career(seed: 84681).clubs
        return try Formation(attackers: AvailableRoster(clubs[28]), defenders: AvailableRoster(clubs[29]),
                             nickel: true, heavy: false, targetDraw: 0.2, leftEdge: left,
                             offensiveWear: [:], defensiveWear: [:])
    }

    func testSpareLinemanHasNoOtherAssignmentAndNamesTheReservedMatchupOnEitherSide() throws {
        for left in [false, true] {
            let group = try formed(left)
            for nose in [true, false] {
                let initial = group.interiorMatchup(overCenter: nose)
                let far = group.offense[left ? 5 : 3], near = group.offense[left ? 3 : 5]
                let blitzer = Blitz(rusher: group.defense[4], lane: .interior, blocker: far,
                                    helperPicksUp: false, replacement: nil, alignment: .init(width: 1.5, depth: 1.0))
                var seen: InteriorLineSupport?
                for seed in 1...64 {
                    var draw = RandomSource(seed: UInt64(seed))
                    XCTAssertNil(group.lineSupport(for: initial, blitz: blitzer, staffInside: true, draw: &draw))
                    if let valid = group.lineSupport(for: initial, blitz: nil, staffInside: true, draw: &draw) {
                        seen = valid
                    }
                }
                let support = try XCTUnwrap(seen)
                XCTAssertEqual(support.primary.blocker.id, initial.blocker.id)
                XCTAssertEqual(support.primary.rusher.id, initial.rusher.id)
                XCTAssertEqual(support.helper.id, nose ? near.id : group.offense[4].id)
                XCTAssertEqual(support.oppositeGuard.id, far.id)
                XCTAssertEqual(support.oppositeRusher.id, group.defense[left ? 1 : 2].id)
                XCTAssertEqual(Set([support.helper.id, support.primary.blocker.id, support.oppositeGuard.id]).count, 3)
                let late = InteriorLineSupport(primary: initial, helper: support.helper, oppositeGuard: far,
                    oppositeRusher: support.oppositeRusher, primaryContact: 0.3, helpArrival: 0.9)
                XCTAssertNil(late.engage(duration: 0.1, seed: 32))
                let reached = try XCTUnwrap((1...32).compactMap { late.engage(duration: 1.8, seed: UInt64($0)) }.first)
                XCTAssertEqual(reached.fact.arrival, 0.9)
                XCTAssertGreaterThan(reached.delay, 0)
                XCTAssertLessThanOrEqual(reached.delay, 1.2)
                let first = InteriorLineSupport(primary: initial, helper: support.helper, oppositeGuard: far,
                    oppositeRusher: support.oppositeRusher, primaryContact: 0.60, helpArrival: 0.45)
                XCTAssertNil(first.engage(duration: 0, seed: 32))
                let joint = try XCTUnwrap((1...32).compactMap { first.engage(duration: 0.6, seed: UInt64($0)) }.first)
                XCTAssertEqual(joint.fact.arrival, 0.60)
            }
        }
    }

    func testActualSetCountsStayWithThePrimaryAndHistoricalTapeDoesNotAcquireHelp() throws {
        let clubs = Career(seed: 84681).clubs
        var legal = 0, unchanged = 0, changed = 0
        for i in 0..<24 {
            var game = try FootballGame(home: clubs[i], away: clubs[31-i], seed: UInt64(41891 + i))
            var calls = [Int:(PassMatchup,UInt64)]()
            game.observePass = { _, id, match, draw in calls[id] = (match,draw) }
            let result = game.finish()
            for event in result.events {
                guard let pass=event.pass, let (match, seed)=calls[event.id], let support=pass.interiorSupport else {continue}
                legal += 1
                XCTAssertLessThanOrEqual(support.arrival, pass.decisionTime)
                XCTAssertTrue(event.offensiveUnit.contains(support.helperID))
                XCTAssertTrue(event.offensiveUnit.contains(support.oppositeGuardID))
                XCTAssertTrue(event.defensiveUnit.contains(support.oppositeRusherID))
                XCTAssertNotEqual(event.sackAllowedBy, support.helperID)
                var without = match
                without.lineSupport = nil
                without.edgeSupport = nil
                without.secondLineSupport = nil
                let old = Passing.resolve(without, seed: seed)
                XCTAssertNil(old.interiorSupport)
                XCTAssertGreaterThanOrEqual(pass.pressureTime, old.pressureTime)
                if pass.pressureTime > old.pressureTime { changed += 1 } else { unchanged += 1 }
                var snap = GameRecord(homeID: result.homeID, awayID: result.awayID)
                snap.chartsSackProtection = true
                snap.append(event)
                XCTAssertEqual(snap.players[support.helperID]?.film?.assignments?.lineHelpGiven, 1)
                XCTAssertEqual(snap.players[support.blockerID]?.film?.assignments?.lineHelpReceived, 1)
                XCTAssertEqual(snap.players[support.helperID]?.film?.passBlocks ?? 0, 0)
                XCTAssertEqual(snap.players[support.blockerID]?.film?.passBlocks, 1)
                // The opposite guard and rusher keep a charted duel only when that rusher has one on the play: the
                // center and inside rusher when the free guard slides out (#20), or the second tackle's duel (#430).
                // Otherwise inside help leaves them uncharted.
                let duels = [event.rusherID, pass.otherRush?.rusherID, pass.oppositeEdge?.rusherID,
                             pass.oppositeInterior?.rusherID, pass.blitz?.rusherID, pass.blitz?.displaced?.rusherID]
                let charted = duels.contains(support.oppositeRusherID) ? 1 : 0
                XCTAssertEqual(snap.players[support.oppositeGuardID]?.film?.passBlocks ?? 0, charted)
                XCTAssertEqual(snap.players[support.oppositeRusherID]?.film?.rushOpportunities ?? 0, charted)
                if legal == 1 {
                    let encoder = JSONEncoder()
                    let data = try encoder.encode(event)
                    let reopened = try JSONDecoder().decode(PlayEvent.self, from: data)
                    XCTAssertEqual(reopened.pass?.interiorSupport, support)
                    XCTAssertTrue(reopened.film(name:String.init).chart.contains { $0.label == "Line help" })
                    var past = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String:Any])
                    var saved = try XCTUnwrap(past["pass"] as? [String:Any])
                    saved.removeValue(forKey:"interiorSupport")
                    past["pass"] = saved
                    let older = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject:past))
                    XCTAssertNil(older.pass?.interiorSupport)
                    XCTAssertFalse(older.film(name:String.init).chart.contains { $0.label == "Line help" })
                }
            }
        }
        XCTAssertGreaterThan(legal, 0)
        XCTAssertGreaterThan(changed, 0)
        XCTAssertGreaterThan(unchanged, 0)
    }
}
