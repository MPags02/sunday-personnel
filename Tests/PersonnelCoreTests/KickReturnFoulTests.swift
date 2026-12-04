import Foundation
import XCTest
@testable import PersonnelCore

final class KickReturnFoulTests: XCTestCase {
    func testHoldingWipesOutTheRunBeyondTheBlockAndUsesHalfTheDistance() {
        let foul = KickReturnFoul(kind: .holding, offenderID: 9, foulSpot: 12, returnEnd: 43)
        XCTAssertEqual(foul.creditedYards(from: 5, yards: 38), 7)
        XCTAssertEqual(foul.enforcedSpot, 6)
    }

    func testCoveragePersonalFoulPreservesReturnCreditAndUsesHalfTheDistance() {
        let foul = KickReturnFoul(kind: .faceMask, offenderID: 9, foulSpot: 88, returnEnd: 88)
        XCTAssertEqual(foul.creditedYards(from: 12, yards: 76), 76)
        XCTAssertEqual(foul.enforcedSpot, 94)
    }

    func testPlacekickFoulsMoveTheSnapAndRespectHalfDistance() {
        let falseStart = KickSnapFoul(kind: .falseStart, offenderID: 7, spot: 85)
        XCTAssertEqual(falseStart.enforcedSpot, 80)
        let earlyRush = KickSnapFoul(kind: .neutralZoneInfraction, offenderID: 9, spot: 93)
        XCTAssertEqual(earlyRush.enforcedSpot, 96)
    }

    func testPuntFieldPositionUsesTheEnforcedSpotAndNetUsesCreditedYards() throws {
        var event = PlayEvent(id: 7, quarter: 1, seconds: 400, offenseID: 2, down: 4, toGo: 8,
                              spot: 35, kind: .punt, yards: 45)
        event.returnYards = 5
        let foul = KickReturnFoul(kind: .blockInBack, offenderID: 9, foulSpot: 25, returnEnd: 52)
        event.kickReturnFoul = foul
        let decoded = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(event))
        XCTAssertEqual(decoded.kickReturnFoul, foul)
        XCTAssertEqual(decoded.yards, 45)
        XCTAssertEqual(decoded.puntFieldPosition?.receivingSpot, 15)
        XCTAssertEqual(decoded.puntFieldPosition?.netYards, 40)
        event.kickReturnFoul = nil
        let old = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(event))
        XCTAssertNil(old.kickReturnFoul)
        XCTAssertEqual(old.puntFieldPosition?.receivingSpot, 25)
    }
}
