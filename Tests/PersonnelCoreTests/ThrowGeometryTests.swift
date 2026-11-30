import Foundation
import XCTest
@testable import PersonnelCore

final class ThrowGeometryTests: XCTestCase {
    func testSameAirYardsRequireDifferentThrowsFromThePocket() {
        let middle = ThrowGeometry(depthBehindLine: 7, lateralDistance: 2, airYards: 12)
        let boundary = ThrowGeometry(depthBehindLine: 7, lateralDistance: 19, airYards: 12)
        let shallowRelease = ThrowGeometry(depthBehindLine: 2, lateralDistance: 19, airYards: 12)
        XCTAssertEqual(middle.length, hypot(19, 2), accuracy: 0.0001)
        XCTAssertGreaterThan(boundary.length, middle.length)
        XCTAssertLessThan(boundary.placementFactor(technique: 75), middle.placementFactor(technique: 75))
        XCTAssertGreaterThan(shallowRelease.placementFactor(technique: 75), boundary.placementFactor(technique: 75))
        XCTAssertGreaterThan(boundary.placementFactor(technique: 91), boundary.placementFactor(technique: 62))
    }

    func testShortTossAndBackwardAirDistanceKeepTheirFieldGeometry() {
        let screen = ThrowGeometry(depthBehindLine: 7, lateralDistance: 4, airYards: -4)
        XCTAssertEqual(screen.length, 5)
        XCTAssertEqual(screen.placementFactor(technique: 60), 1)
        let slot = ThrowGeometry.pocket(airYards: 18, alignment: .slot, releaseTime: 2.7, seed: 4108)
        let wide = ThrowGeometry.pocket(airYards: 18, alignment: .outside, releaseTime: 2.7, seed: 4108)
        XCTAssertEqual(slot.depthBehindLine, wide.depthBehindLine)
        XCTAssertGreaterThan(wide.lateralDistance, slot.lateralDistance)
        XCTAssertGreaterThan(slot.placementFactor(technique: 80), wide.placementFactor(technique: 80))
    }
}
