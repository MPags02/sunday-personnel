import XCTest
@testable import PersonnelCore

final class RouteDepthShapeTests: XCTestCase {
    private func depths(deep: Bool) -> [Int] {
        let qb = Career(seed: 64511).clubs[0].depth(at: .qb)[0]
        return (0..<2000).map { ReceivingPlay.targetDepth(qb: qb, deep: deep, backRelease: false, draw: (Double($0) + 0.5) / 2000) }
    }

    func testFullDropRoutesRunToNineteenYardsAndMostlyBreakAtTheIntermediateLevel() {
        let depths = depths(deep: false)
        XCTAssertEqual(depths.min(), 1)
        XCTAssertEqual(depths.max(), 19)
        func share(_ range: ClosedRange<Int>) -> Double { Double(depths.filter { range.contains($0) }.count) / Double(depths.count) }
        // The quick game supplies most throws from three to seven yards, so routes off the full drop are what is
        // left of the NFL's reads: about a quarter there, and most from eight to nineteen.
        XCTAssertEqual(share(3...7), 0.251, accuracy: 0.02)
        XCTAssertEqual(share(8...12), 0.337, accuracy: 0.02)
        XCTAssertEqual(share(13...19), 0.318, accuracy: 0.02)
        // No cliff between neighboring yards past the quick game.
        let counts = Dictionary(grouping: depths, by: { $0 }).mapValues(\.count)
        for yard in 8..<19 { XCTAssertGreaterThan(counts[yard + 1]!, counts[yard]! * 2 / 3, "yard \(yard)") }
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
