import XCTest
@testable import PersonnelCore

final class RouteDepthShapeTests: XCTestCase {
    private func depths(deep: Bool) -> [Int] {
        let qb = Career(seed: 64511).clubs[0].depth(at: .qb)[0]
        return (0..<2000).map { ReceivingPlay.targetDepth(qb: qb, deep: deep, backRelease: false, draw: (Double($0) + 0.5) / 2000) }
    }

    func testUnderneathRoutesPeakShortAndTaperThroughTheIntermediateLevel() {
        let depths = depths(deep: false)
        let counts = Dictionary(grouping: depths, by: { $0 }).mapValues(\.count)
        XCTAssertEqual(depths.min(), 1)
        XCTAssertEqual(depths.max(), 19)
        // NFL targets peak at four to five air yards, then thin out without a cliff.
        let peak = counts.max { $0.value < $1.value }!.key
        XCTAssertTrue((4...5).contains(peak))
        XCTAssertGreaterThan(counts[5]!, 2 * counts[12]!)
        XCTAssertGreaterThan(counts[13]!, counts[12]! / 2)
        let intermediate = Double(depths.filter { $0 >= 13 }.count) / Double(depths.count)
        XCTAssertEqual(intermediate, 0.19, accuracy: 0.02)
    }

    func testDeepShotsStartAtTwentyAndThinOut() {
        let depths = depths(deep: true)
        let counts = Dictionary(grouping: depths, by: { $0 }).mapValues(\.count)
        XCTAssertEqual(depths.min(), 20)
        XCTAssertGreaterThan(counts[20]!, counts[29]!)
        XCTAssertGreaterThan(depths.max()!, 40)
        XCTAssertEqual(Double(depths.filter { $0 > 35 }.count) / Double(depths.count), 0.225, accuracy: 0.02)
    }
}
