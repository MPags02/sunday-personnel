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

    private func release(beaten: Bool) -> PuntRelease {
        PuntRelease(left: .init(gunnerID: 1, blockerID: 11, helperID: nil, beatJam: beaten, margin: 2),
                    right: .init(gunnerID: 2, blockerID: 12, helperID: nil, beatJam: beaten, margin: 3))
    }

    /// A jammer who has lost his gunner holds more often than one who is holding him up, the flag goes on
    /// one of the two jammers, and it is marked off from where the kick ended (#590).
    func testAJammerWhoLosesHisGunnerHoldsMoreOftenAndTheFlagIsMarkedFromTheEndOfTheKick() {
        var beaten = 0, heldUp = 0
        let trials = 40_000
        for seed in 0..<trials {
            let key = UInt64(seed) &* 0x9e37_79b9_7f4a_7c15
            if let flag = KickReturnFoul.onJam(release(beaten: true), deadSpot: 40, seed: key) {
                beaten += 1
                XCTAssertEqual(flag.kind, .holding)
                XCTAssertTrue([11, 12].contains(flag.offenderID))
                XCTAssertEqual(flag.enforcedSpot, 30)
            }
            if KickReturnFoul.onJam(release(beaten: false), deadSpot: 40, seed: key) != nil { heldUp += 1 }
        }
        XCTAssertGreaterThan(beaten, heldUp * 2)
        XCTAssertGreaterThan(heldUp, 0)
        // Two jammers, each with his own chance.
        let expected = 1 - pow(1 - KickReturnFoul.jamHold.beaten, 2)
        XCTAssertEqual(Double(beaten) / Double(trials), expected, accuracy: 0.006)
        let deep = (0..<5_000).lazy.compactMap { KickReturnFoul.onJam(self.release(beaten: true), deadSpot: 12, seed: UInt64($0)) }.first
        XCTAssertEqual(deep?.enforcedSpot, 6, "Half the distance inside the 20.")
    }

    /// In real games the hold shows on punts that were fair caught or left to roll as well as on returns, the
    /// receiving team starts at the marked spot, and a punt nobody returned still records no return.
    func testAHoldAtTheLineMovesTheReceivingTeamBackWhateverHappenedToThePunt() throws {
        let career = Career(seed: 5)
        var unreturned = 0, checked = 0
        for seed in 0..<80 where unreturned < 3 {
            var game = try FootballGame(home: career.clubs[seed % 32], away: career.clubs[(seed + 7) % 32], seed: UInt64(seed))
            let events = game.finish().events
            for (index, event) in events.enumerated() where event.kind == .punt {
                guard let flag = event.kickReturnFoul, flag.kind == .holding, let chart = event.puntChart else { continue }
                if event.returnerID == nil {
                    unreturned += 1
                    XCTAssertNil(event.returnYards)
                    XCTAssertTrue(event.detail.contains("Holding"), event.detail)
                }
                guard events.indices.contains(index + 1) else { continue }
                let next = events[index + 1]
                guard next.offenseID == chart.receivingClub, next.kind != .kickoff, next.quarter == event.quarter else { continue }
                XCTAssertEqual(next.spot, flag.enforcedSpot, event.detail)
                checked += 1
            }
        }
        XCTAssertGreaterThanOrEqual(unreturned, 3, "Holds on punts that were not returned")
        XCTAssertGreaterThan(checked, 0)
    }
}
