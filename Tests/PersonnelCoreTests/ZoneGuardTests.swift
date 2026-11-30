import XCTest
@testable import PersonnelCore

final class ZoneGuardTests: XCTestCase {
    func testZoneMovementComesFromTheGuardOnTheCalledSideAfterADepthChange() throws {
        let clubs = Career(seed: 80711).clubs
        var club = clubs[3]
        club.plan.offense = .zone
        let defense = try AvailableRoster(clubs[5])
        let guards = club.depth(at: .og).filter { $0.weeksOut == 0 }
        XCTAssertGreaterThanOrEqual(guards.count, 2)
        let fast = guards[0].id, slow = guards[1].id
        for index in club.players.indices {
            switch club.players[index].id {
            case fast: club.players[index].skills.speed = 90
            case slow: club.players[index].skills.speed = 45
            default: break
            }
        }
        func group(_ left: Bool) throws -> Formation {
            Formation(attackers: try AvailableRoster(club), defenders: defense, nickel: false, heavy: false,
                      targetDraw: 0.5, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
        }
        let left = try group(true), right = try group(false)
        XCTAssertEqual(left.offense[3].id, fast)
        XCTAssertEqual(right.offense[5].id, slow)
        club.move(slow, to: 0)
        let newLeft = try group(true), newRight = try group(false)
        XCTAssertEqual(newLeft.offense[3].id, slow)
        XCTAssertEqual(newRight.offense[5].id, fast)
        XCTAssertEqual(left.runBlock - newLeft.runBlock, 15, accuracy: 1e-8)
        XCTAssertEqual(newRight.runBlock - right.runBlock, 15, accuracy: 1e-8)
        XCTAssertEqual(left.protection, newLeft.protection, accuracy: 1e-8)

        club.plan.offense = .protected
        let powerLeft = try group(true), powerRight = try group(false)
        club.move(fast, to: 0)
        XCTAssertEqual(try group(true).runBlock, powerLeft.runBlock, accuracy: 1e-8)
        XCTAssertEqual(try group(false).runBlock, powerRight.runBlock, accuracy: 1e-8)
    }
}
