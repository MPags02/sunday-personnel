import XCTest
@testable import PersonnelCore

final class ClockPlayCallingTests: XCTestCase {
    func testRunningClockReflectsTimeAndScore() {
        let samples = (0..<100).map { Double($0) / 100 }
        func runoff(_ quarter: Int, _ seconds: Int, _ margin: Int, kneeling: Bool = false) -> [Int] {
            samples.map { GameClockTiming.runoff(quarter: quarter, atWhistle: seconds, margin: margin,
                                                 kneeling: kneeling, draw: $0) }
        }
        func total(_ samples: [Int]) -> Int { samples.reduce(0, +) }

        let ordinary = runoff(1, 400, 0)
        XCTAssertLessThan(total(runoff(2, 90, 7)), total(ordinary))
        XCTAssertLessThan(total(runoff(4, 220, -13)), total(runoff(4, 220, -3)))
        XCTAssertLessThan(total(runoff(4, 40, 0)), total(runoff(4, 90, 0)))
        XCTAssertGreaterThan(total(runoff(4, 90, 7)), total(ordinary))
        XCTAssertTrue(runoff(4, 30, 7, kneeling: true).allSatisfy { (38...40).contains($0) })
    }

    func testClockKeepsRunningThroughTheEndOfAnExplosiveGain() {
        var play = PlayEvent(id: 0, quarter: 1, seconds: 600, offenseID: 0, down: 1,
                             toGo: 10, spot: 20, kind: .run, yards: 4)
        let short = GameClockTiming.liveSeconds(on: play, draw: 3)
        play.yards = 39
        XCTAssertGreaterThan(GameClockTiming.liveSeconds(on: play, draw: 3), short)
        play.kind = .kneel
        XCTAssertEqual(GameClockTiming.liveSeconds(on: play, draw: 3), 1)
    }

    func testCoordinatorProtectsAThreeScoreLeadEarlierButCanStillThrowOnThirdAndLong() {
        let coach = StaffPlan(offense: .spread, defense: .quarters)
        func rate(lead: Int, down: Int = 1, timeouts: Int = 3) -> Double {
            coach.passCallRate(quarter: 3, seconds: 550, margin: lead, down: down, distance: 8, trailingTimeouts: timeouts)
        }
        XCTAssertEqual(rate(lead: 9), rate(lead: 16))
        XCTAssertLessThan(rate(lead: 17), rate(lead: 16))
        XCTAssertLessThan(rate(lead: 25), rate(lead: 24))
        XCTAssertGreaterThan(rate(lead: 25, down: 3), rate(lead: 25))
        XCTAssertGreaterThan(rate(lead: 17, timeouts: 3), rate(lead: 17, timeouts: 0))
    }

    func testScoreTimeDistanceAndTimeoutsChangeTheSameOffensesCall() {
        let coach = StaffPlan(offense: .spread, defense: .quarters)
        func rate(_ margin: Int, _ seconds: Int = 100, _ down: Int = 1, _ timeouts: Int = 1) -> Double {
            coach.passCallRate(quarter: 4, seconds: seconds, margin: margin, down: down, distance: 7,
                               trailingTimeouts: timeouts)
        }
        XCTAssertLessThan(rate(3), rate(0))
        XCTAssertGreaterThan(rate(-3), rate(0))
        XCTAssertLessThan(rate(10, 420), rate(3, 420))
        XCTAssertGreaterThan(rate(-10, 420), rate(-3, 420))
        XCTAssertLessThan(rate(3, 100), rate(3, 700))
        XCTAssertGreaterThan(rate(-3, 100), rate(-3, 700))
        XCTAssertGreaterThan(rate(3, 100, 3), rate(3, 100, 1))
        XCTAssertGreaterThan(rate(3, 100, 1, 3), rate(3, 100, 1, 0))
        XCTAssertLessThan(rate(-3, 100, 1, 3), rate(-3, 100, 1, 0))
    }

    func testSecondAndLongLeansTowardThePassWithoutChangingThirdDown() {
        for scheme in Attack.allCases {
            let coach = StaffPlan(offense: scheme, defense: .quarters)
            func rate(_ down: Int, _ distance: Int) -> Double {
                coach.passCallRate(quarter: 1, seconds: 600, margin: 0, down: down, distance: distance, trailingTimeouts: 3)
            }
            // Behind schedule when four or more yards are needed on every remaining down.
            XCTAssertEqual(rate(2, 6), rate(2, 7))
            XCTAssertEqual(rate(2, 8) - rate(2, 7), 0.12, accuracy: 1e-9)
            XCTAssertEqual(rate(2, 15), rate(2, 8))
            XCTAssertEqual(rate(1, 10), scheme.passRate, accuracy: 1e-9)
            XCTAssertEqual(rate(1, 12) - rate(1, 11), 0.08, accuracy: 1e-9)
            XCTAssertLessThan(rate(2, 10), rate(3, 10))
            // Third and fourth down keep the pass lean from four yards.
            XCTAssertEqual(rate(3, 4) - rate(3, 3), 0.24, accuracy: 1e-9)
            XCTAssertEqual(rate(4, 9), rate(3, 9))
            XCTAssertEqual(rate(2, 2), scheme.passRate - 0.18, accuracy: 1e-9)
        }
    }

    func testCoachingIdentityAndTheOvertimeReplySurviveTheRegulationAdjustment() {
        let run = StaffPlan(offense: .zone, defense: .quarters)
        let pass = StaffPlan(offense: .spread, defense: .quarters)
        for quarter in 1...4 {
            XCTAssertGreaterThan(pass.passCallRate(quarter: quarter, seconds: 180, margin: 3, down: 1, distance: 10, trailingTimeouts: 1),
                                 run.passCallRate(quarter: quarter, seconds: 180, margin: 3, down: 1, distance: 10, trailingTimeouts: 1))
        }
        XCTAssertEqual(run.passCallRate(quarter: 1, seconds: 80, margin: -17, down: 1, distance: 10, trailingTimeouts: 1), run.offense.passRate)
        XCTAssertEqual(run.passCallRate(quarter: 5, seconds: 80, margin: -3, down: 1, distance: 10, trailingTimeouts: 1), run.offense.passRate + 0.21)
    }
}
