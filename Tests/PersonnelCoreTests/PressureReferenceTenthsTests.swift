import XCTest
@testable import PersonnelCore

/// #592: the three-step rates keep their tenths, and a reference saved before that still reads its hundredths.
final class PressureReferenceTenthsTests: XCTestCase {
    func testAThreeStepEdgeRushKeepsItsTenths() {
        let reference = PressureReference(deep: false, helped: false, manPressure: false, pressured: false,
                                          lane: .edge, threeStep: true)
        XCTAssertEqual(reference.expected, 0.034, accuracy: 1e-9)
        let twice = reference.combined(with: reference)
        XCTAssertEqual(twice.expected, 0.068, accuracy: 1e-9)
    }

    func testAFullDropRushReadsAsBefore() {
        let reference = PressureReference(deep: false, helped: false, manPressure: false, pressured: true, lane: .edge)
        XCTAssertEqual(reference.expected, 0.09, accuracy: 1e-9)
    }

    func testAReferenceSavedBeforeTenthsStillReads() throws {
        let saved = #"{"sets":3,"pressures":1,"expectedHundredths":27}"#.data(using: .utf8)!
        let old = try JSONDecoder().decode(PressureReference.self, from: saved)
        XCTAssertEqual(old.expected, 0.27, accuracy: 1e-9)
        let quick = PressureReference(deep: false, helped: false, manPressure: false, pressured: false,
                                      lane: .edge, threeStep: true)
        XCTAssertEqual(old.combined(with: quick).expected, 0.304, accuracy: 1e-9)
        XCTAssertEqual(quick.combined(with: old).expected, 0.304, accuracy: 1e-9)
    }
}
