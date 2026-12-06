import XCTest
@testable import PersonnelCore

final class CompletionBoundaryTests: XCTestCase {
    private func run(width: Double, time: Double) -> CatchRun {
        CatchRun(catchPoint: FieldPoint(depth: 20, width: width), flight: 1, afterCatch: time,
                 yardsAfterCatch: 2, pocketDepth: 7)
    }

    func testSameStopNeedsEnoughLateralRoomToReachTheSideline() throws {
        func exit(width: Double, time: Double) -> CompletionBoundary? {
            CompletionBoundary.resolve(run: run(width: width, time: time), speed: 8.4, pattern: .corner,
                                       leverage: .alongside, tackler: 42, clockPressure: 1, seed: 43401)
        }
        let pushed = try XCTUnwrap(exit(width: 20, time: 2.3))
        XCTAssertEqual(pushed.forcedBy, 42)
        XCTAssertGreaterThan(pushed.catchDistanceTenths, 0)
        XCTAssertNil(exit(width: 20, time: 0.05))
        XCTAssertNotNil(exit(width: 26, time: 0.72))
        XCTAssertNil(exit(width: 4, time: 0.72))
        XCTAssertEqual(exit(width: -20, time: 2.3), pushed)
    }

    func testOnlyAChartedPushOutCountsAsASoloTackleOnABoundaryCatch() throws {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 40, offenseID: 0, down: 1, toGo: 10, spot: 30,
                             kind: .completion, yards: 22)
        play.defensiveUnit = [42, 43]
        play.ranOutOfBounds = true
        play.tackle = TackleCredit(playerID: 42, assistID: 43, shared: true)

        var older = play
        older.finishTackleChart()
        XCTAssertNil(older.tackle)

        var steppedOut = play
        steppedOut.completionBoundary = CompletionBoundary(catchDistanceTenths: 8, forcedBy: nil)
        steppedOut.finishTackleChart()
        XCTAssertNil(steppedOut.tackle)

        play.completionBoundary = CompletionBoundary(catchDistanceTenths: 8, forcedBy: 42)
        play.finishTackleChart()
        XCTAssertTrue(play.tackleEligible)
        XCTAssertEqual(play.tackle, TackleCredit(playerID: 42))

        let restored = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play))
        XCTAssertEqual(restored.completionBoundary, play.completionBoundary)
        XCTAssertEqual(restored.tackle, play.tackle)
    }
}
