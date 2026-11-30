import XCTest
@testable import PersonnelCore

final class ClockPlayCallingTests: XCTestCase {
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
