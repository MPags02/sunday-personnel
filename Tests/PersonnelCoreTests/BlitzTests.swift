import XCTest
@testable import PersonnelCore

final class BlitzTests: XCTestCase {
    func testRusherCoverageProtectionAndSavedSacksAgree() throws {
        let league = Career(seed: 64513)
        var rushPositions = Set<Position>(), sacks = 0, free = 0, pickups = 0, rotations = 0
        for i in 0..<32 {
            let offense = league.clubs[i]
            var defense = league.clubs[(i + 1) % 32]
            defense.plan.blitzRate = 0.60
            var game = try FootballGame(home: offense, away: defense, seed: UInt64(42400 + i))
            let record = game.finish()
            let positions = Dictionary(uniqueKeysWithValues: defense.players.map { ($0.id, $0.position) })
            for snap in record.events where snap.offenseID == offense.id {
                guard let pass = snap.pass, let call = pass.blitz else { continue }
                XCTAssertTrue(snap.defensiveUnit.contains(call.rusherID))
                XCTAssertNotEqual(snap.coverID, call.rusherID)
                XCTAssertNotEqual(pass.secondRead?.defenderID, call.rusherID)
                XCTAssertNotEqual(pass.outletCoverage?.defenderID, call.rusherID)
                if let cover = call.rotationID {
                    XCTAssertTrue(snap.defensiveUnit.contains(cover))
                    XCTAssertNotEqual(cover, call.rusherID)
                    rotations += 1
                }
                if call.helperPicksUp {
                    XCTAssertEqual(pass.pickup?.playerID, call.blockerID)
                    XCTAssertEqual(snap.pickupOpponentID, call.rusherID)
                    pickups += 1
                }
                if call.arrivedFirst {
                    XCTAssertEqual(snap.rusherID, call.rusherID)
                    XCTAssertEqual(snap.blockerID, call.blockerID)
                    if call.blockerID == nil { XCTAssertNil(snap.sackAllowedBy); free += 1 }
                    if snap.kind == .sack {
                        XCTAssertEqual(snap.defenderID, try XCTUnwrap(pass.sackFinish).firstID)
                        XCTAssertTrue(snap.defensiveUnit.contains(try XCTUnwrap(snap.defenderID)))
                        if let pos = positions[call.rusherID] { rushPositions.insert(pos) }
                        let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(snap))
                        XCTAssertEqual(saved.sackResponsibility, snap.sackResponsibility)
                        XCTAssertEqual(saved.film(name: String.init).credits, snap.film(name: String.init).credits)
                        XCTAssertEqual(saved.film(name: String.init).chart, snap.film(name: String.init).chart)
                        sacks += 1
                    }
                }
            }
        }
        XCTAssertTrue(rushPositions.contains(.lb))
        XCTAssertGreaterThan(sacks, 0)
        XCTAssertGreaterThan(free, 0)
        XCTAssertGreaterThan(pickups, 0)
        XCTAssertGreaterThan(rotations, 0)
    }
}
