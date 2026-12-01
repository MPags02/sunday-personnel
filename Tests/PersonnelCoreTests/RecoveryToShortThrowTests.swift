import XCTest
@testable import PersonnelCore

final class RecoveryToShortThrowTests: XCTestCase {
    private func arrival(_ corner: Athlete, forward: Double, across: Double = 0, watching: Bool = true) -> FieldCatchPoint.Arrival {
        .init(defender: corner, distance: hypot(forward, across), markerTrackedBall: watching,
              position: .init(forward: forward, lateral: across, motion: 0.5))
    }

    func testAReachableBallDependsOnBothPlayersAndTheSideOfTheRoute() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let behind = arrival(corner, forward: -1.4)
        let ahead = arrival(corner, forward: 1.4)
        let alongside = arrival(corner, forward: 0, across: 1.4)
        func touches(_ location: FieldCatchPoint.Arrival, short: Double, across: Double, receiverBack: Double = 0) -> Bool {
            FieldCatchPoint.reachesBallFirst(location, receiver: receiver, short: short, across: across, receiverBack: receiverBack)
        }
        XCTAssertTrue(touches(behind, short: 1.1, across: 0))
        XCTAssertFalse(touches(ahead, short: 1.1, across: 0))
        XCTAssertFalse(touches(behind, short: 1.1, across: 0, receiverBack: 1))
        XCTAssertTrue(touches(alongside, short: 0, across: 1.1))
        XCTAssertFalse(touches(alongside, short: 0, across: -1.1))
        let atBall = behind.relativeToBall(short: 1.1, across: 0.2)
        XCTAssertEqual(atBall.position.forward, -0.3, accuracy: 0.00001)
        XCTAssertEqual(atBall.position.lateral, -0.2, accuracy: 0.00001)
        XCTAssertEqual(atBall.distance, hypot(0.3, 0.2), accuracy: 0.00001)
    }

    func testTrackingAndPlacementDetermineWhetherTheTrailingDefenderCanTouchTheBall() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let watching = arrival(corner, forward: -0.85)
        let turned = arrival(corner, forward: -0.85, watching: false)
        let outsideReach = arrival(corner, forward: -1.99)
        var touched = 0
        for seed: UInt64 in 0..<500 {
            if FieldCatchPoint.recoversToBall(watching, receiver: receiver, placement: 0.8, seed: seed) { touched += 1 }
            XCTAssertFalse(FieldCatchPoint.recoversToBall(turned, receiver: receiver, placement: 0.8, seed: seed))
            XCTAssertFalse(FieldCatchPoint.recoversToBall(outsideReach, receiver: receiver, placement: 0.8, seed: seed))
        }
        XCTAssertGreaterThan(touched, 0)
        XCTAssertLessThan(touched, 500)
    }

    func testTheReceiverAndTheMarkerHaveToReachTheSameShortBall() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let qb = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let geometry = ThrowGeometry(depthBehindLine: 7, lateralDistance: 12, airYards: 28)
        let marker = arrival(corner, forward: -1.50)
        var fielded = 0, disputed = 0
        for seed: UInt64 in 0..<500 {
            let location = FieldCatchPoint.adjustToShortThrow(geometry: geometry, flight: 1.6, quarterback: qb,
                receiver: receiver, marker: nil, miss: 0.25, seed: seed)
            let withMarker = FieldCatchPoint.adjustToShortThrow(geometry: geometry, flight: 1.6, quarterback: qb,
                receiver: receiver, marker: marker, miss: 0.25, seed: seed)
            XCTAssertEqual(location?.short, withMarker?.short)
            if let location {
                XCTAssertGreaterThan(location.short, 0)
                XCTAssertFalse(location.touched)
                fielded += 1
            }
            if withMarker?.touched == true { disputed += 1 }
            XCTAssertNil(FieldCatchPoint.adjustToShortThrow(geometry: geometry, flight: 0.2, quarterback: qb,
                receiver: receiver, marker: marker, miss: 0.25, seed: seed))
            XCTAssertNil(FieldCatchPoint.adjustToShortThrow(geometry: geometry, flight: 1.6, quarterback: qb,
                receiver: receiver, marker: marker, miss: 0.999, seed: seed))
        }
        XCTAssertGreaterThan(disputed, 0)
        XCTAssertGreaterThan(fielded, disputed)
        XCTAssertLessThan(fielded, 500)
    }
}
