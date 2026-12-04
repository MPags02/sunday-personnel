import XCTest
@testable import PersonnelCore

/// #261: a spring bid for a player who would not start is scored by what he adds over the player now in the depth slot
/// he would take, by the club's own read, at the position's weight.
final class DepthBidGainTests: XCTestCase {
    func testTheGainIsOverThePlayerInTheSlotHeWouldTake() {
        let room = [80.0, 66.0, 55.0]
        XCTAssertNil(Career.depthGain(81, depth: room, seats: 1, rosterSize: 4), "a player who would start is not a depth signing")
        XCTAssertEqual(Career.depthGain(70, depth: room, seats: 1, rosterSize: 4), 4, "takes the second slot from the 66")
        XCTAssertEqual(Career.depthGain(60, depth: room, seats: 1, rosterSize: 4), 5, "takes the third slot from the 55")
        XCTAssertEqual(Career.depthGain(52, depth: room, seats: 1, rosterSize: 4), 2, "below everyone: over replacement level")
        XCTAssertEqual(Career.depthGain(45, depth: room, seats: 1, rosterSize: 4), 0, "never below zero")
        XCTAssertNil(Career.depthGain(60, depth: [80], seats: 2, rosterSize: 4), "an open starting job is not a depth slot")
        XCTAssertEqual(Career.depthGain(66, depth: [80, 70, 66], seats: 2, rosterSize: 4), 16, "a tie does not displace the 66: he fills the next, empty slot")
    }

    func testAPlayerWhoWouldRankBehindAFullRoomAddsNothing() {
        XCTAssertEqual(Career.depthGain(66, depth: [80, 70, 66], seats: 1, rosterSize: 3), 0, "ties the last man in a full room")
        XCTAssertEqual(Career.depthGain(52, depth: [80, 70, 66], seats: 1, rosterSize: 3), 0, "below a full room")
        XCTAssertEqual(Career.depthGain(60, depth: [80, 70, 66, 58], seats: 1, rosterSize: 3), 0, "only outranks a man beyond the room")
        XCTAssertEqual(Career.depthGain(68, depth: [80, 70, 66], seats: 1, rosterSize: 3), 2, "still displaces the last man")
        XCTAssertEqual(Career.springContribution(66, position: .qb, depth: [80, 70, 66], seats: 1), 0,
                       "a fourth quarterback adds nothing to a full three-man room")
    }

    func testADepthBidIsWorthMoreWhenTheSlotHeWouldTakeIsWeaker() {
        let weakRoom = Career.springContribution(60, position: .lb, depth: [80, 52, 45], seats: 1)
        let strongRoom = Career.springContribution(60, position: .lb, depth: [80, 59, 58], seats: 1)
        XCTAssertGreaterThan(weakRoom, strongRoom, "the same player adds more behind a weak backup")
        XCTAssertEqual(Career.springContribution(48, position: .lb, depth: [80, 66, 55], seats: 1), 0,
                       "a player who adds nothing over the room is worth nothing as depth")
    }

    func testTheSameGainIsWorthMoreAtAPositionThatPaysMore() {
        let room = [80.0, 60.0]
        let quarterback = Career.springContribution(66, position: .qb, depth: room, seats: 1)
        let linebacker = Career.springContribution(66, position: .lb, depth: room, seats: 1)
        let kicker = Career.springContribution(66, position: .k, depth: room, seats: 1)
        XCTAssertGreaterThan(quarterback, linebacker)
        XCTAssertGreaterThan(linebacker, kicker)
    }

    func testAPlayerWhoWouldStartIsStillScoredByHisGrade() {
        XCTAssertEqual(Career.springContribution(80, position: .lb, depth: [70, 60], seats: 1), 1, accuracy: 1e-9)
        XCTAssertEqual(Career.springContribution(70, position: .lb, depth: nil, seats: 1), 20.0 / 30, accuracy: 1e-9)
        XCTAssertEqual(Career.springContribution(52, position: .lb, depth: [], seats: 1), 0.15, accuracy: 1e-9)
    }
}
