import XCTest
@testable import PersonnelCore

final class RecoveryToShortThrowTests: XCTestCase {
    func testTrackingAndPlacementDetermineWhetherTheTrailingDefenderCanTouchTheBall() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let watching = FieldCatchPoint.Arrival(defender: corner, distance: 0.85, markerTrackedBall: true)
        let turned = FieldCatchPoint.Arrival(defender: corner, distance: 0.85, markerTrackedBall: false)
        let outsideReach = FieldCatchPoint.Arrival(defender: corner, distance: 1.99, markerTrackedBall: true)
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
        let marker = FieldCatchPoint.Arrival(defender: corner, distance: 1.50, markerTrackedBall: true)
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
