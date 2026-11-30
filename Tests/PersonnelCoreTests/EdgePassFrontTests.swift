import XCTest
@testable import PersonnelCore

final class EdgePassFrontTests: XCTestCase {
    func testBothTacklesFaceTheirOwnEndsAndAnOccupiedTackleCannotGradeTwice() throws {
        let clubs = Career(seed: 84681).clubs
        for left in [false, true] {
            let group = try Formation(attackers: AvailableRoster(clubs[0]), defenders: AvailableRoster(clubs[1]),
                                      nickel: true, heavy: false, targetDraw: 0.2, leftEdge: left,
                                      offensiveWear: [:], defensiveWear: [:])
            let pair = try XCTUnwrap(group.edgeFront(blitzer: nil))
            XCTAssertEqual(pair.near.blocker.id, group.offense[left ? 2 : 6].id)
            XCTAssertEqual(pair.near.rusher.id, group.defense[left ? 3 : 0].id)
            XCTAssertEqual(pair.far.blocker.id, group.offense[left ? 6 : 2].id)
            XCTAssertEqual(pair.far.rusher.id, group.defense[left ? 0 : 3].id)
            let fan = Blitz(rusher: group.defense[9], lane: .edge, blocker: pair.far.blocker,
                            helperPicksUp: false, replacement: nil, alignment: .init(width: 8, depth: 2))
            XCTAssertNil(group.edgeFront(blitzer: fan))
            let pickup = Blitz(rusher: group.defense[9], lane: .edge, blocker: group.back,
                               helperPicksUp: true, replacement: nil, alignment: fan.alignment)
            XCTAssertNotNil(group.edgeFront(blitzer: pickup))
            var switches = 0
            for seed in 1...128 {
                let without = pair.resolve(nearTime: 2.4, pathDelay: 0, pocketDepth: 6, learning: 0,
                                           shared: 0.22, chip: 0, seed: UInt64(seed))
                let helped = pair.resolve(nearTime: 2.4, pathDelay: 0, pocketDepth: 6, learning: 0,
                                          shared: 0.22, chip: 0.65, seed: UInt64(seed))
                func clock(_ result: EdgePassFront.Result, _ rusher: Int) -> Double {
                    result.first.rusher.id == rusher ? result.arrival : result.otherArrival
                }
                XCTAssertEqual(clock(helped, pair.far.rusher.id), clock(without, pair.far.rusher.id), accuracy: 0.00001)
                XCTAssertEqual(clock(helped, pair.near.rusher.id) - clock(without, pair.near.rusher.id), 0.65, accuracy: 0.00001)
                XCTAssertEqual(helped.withoutChip, without.arrival, accuracy: 0.00001)
                if helped.first.rusher.id != without.first.rusher.id { switches += 1 }
            }
            XCTAssertGreaterThan(switches, 0)
        }
    }

    func testActualBookKeepsEveryEdgePressureSackAndTackleOnItsOwnMatchup() throws {
        let clubs = Career(seed: 84681).clubs
        var first = 0, joined = 0, charged = 0, old = 0
        for i in 0..<16 {
            var game = try FootballGame(home: clubs[i], away: clubs[31-i], seed: UInt64(41930+i))
            var calls = [Int: PassMatchup]()
            game.observePass = { _, id, m, _ in calls[id] = m }
            let book = game.finish()
            for e in book.events {
                guard let pass = e.pass, let m = calls[e.id] else { continue }
                guard let pair = m.edgeFront else { XCTAssertNil(pass.otherEdge); continue }
                guard let other = pass.otherEdge else { continue } // A pre-snap foul can remove the snap.
                let remaining = other.rusherID == pair.near.rusher.id ? pair.near : pair.far
                XCTAssertEqual(other.blockerID, remaining.blocker.id)
                XCTAssertTrue(e.defensiveUnit.contains(other.rusherID))
                XCTAssertTrue(e.offensiveUnit.contains(other.blockerID))
                if e.rusherID == pair.far.rusher.id && pass.pressured {
                    first += 1
                    XCTAssertEqual(e.blockerID, pair.far.blocker.id)
                    if let allowed = e.sackAllowedBy { charged += 1; XCTAssertEqual(allowed, pair.far.blocker.id) }
                }
                if let arrival = e.additionalPressureParticipants.first(where: { $0.rusherID == pair.far.rusher.id }) {
                    joined += 1
                    let cutoff = pass.sackFinish?.sharedID == arrival.rusherID ? pass.sackFinish?.sharedContact : nil
                    XCTAssertLessThanOrEqual(arrival.arrival, cutoff ?? pass.actionTime)
                    XCTAssertNotEqual(e.rusherID, arrival.rusherID)
                    XCTAssertNotEqual(e.sackAllowedBy, pair.far.blocker.id)
                }
                if old == 0 {
                    let encoder = JSONEncoder()
                    let fresh = try JSONDecoder().decode(PlayEvent.self, from: encoder.encode(e))
                    XCTAssertEqual(fresh.pass?.otherEdge, other)
                    var past = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(e)) as? [String: Any])
                    var evidence = try XCTUnwrap(past["pass"] as? [String: Any])
                    evidence.removeValue(forKey: "otherEdge")
                    past["pass"] = evidence
                    let saved = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: past))
                    XCTAssertNil(saved.pass?.otherEdge)
                    XCTAssertEqual(saved.pass?.otherInterior, pass.otherInterior)
                    old += 1
                }
            }
        }
        XCTAssertGreaterThan(first, 0)
        XCTAssertGreaterThan(joined, 0)
        XCTAssertGreaterThan(charged, 0)
        XCTAssertEqual(old, 1)
    }
}
