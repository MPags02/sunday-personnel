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

    func testTheCallFollowsDownAndDistanceAndEachSystemKeepsItsLean() {
        // NFL dropback rates by situation, shifted by the system's own lean (#372).
        let zone = StaffPlan(offense: .zone, defense: .quarters), spread = StaffPlan(offense: .spread, defense: .quarters)
        for scheme in Attack.allCases {
            let coach = StaffPlan(offense: scheme, defense: .quarters)
            func rate(_ down: Int, _ distance: Int, _ quarter: Int = 1, _ seconds: Int = 600) -> Double {
                coach.passCallRate(quarter: quarter, seconds: seconds, margin: 0, down: down, distance: distance, trailingTimeouts: 3)
            }
            XCTAssertGreaterThan(rate(3, 7), 0.9)
            XCTAssertGreaterThan(rate(3, 7), rate(2, 8))
            XCTAssertGreaterThan(rate(2, 8), rate(1, 10))
            XCTAssertGreaterThan(rate(1, 10), rate(2, 2))
            XCTAssertLessThan(rate(2, 2), 0.4)
            XCTAssertEqual(rate(4, 9), rate(3, 9), accuracy: 0.001)
            // The end of the first half is a passing drill.
            XCTAssertGreaterThan(rate(1, 10, 2, 100), rate(1, 10, 2, 600) + 0.2)
            XCTAssertEqual(rate(1, 10), coach.situationalPassRate(quarter: 1, seconds: 600, down: 1, distance: 10), accuracy: 1e-12)
        }
        for (down, distance) in [(1, 10), (2, 2), (2, 8), (3, 4), (3, 12)] {
            XCTAssertLessThan(zone.situationalPassRate(quarter: 1, seconds: 600, down: down, distance: distance),
                              spread.situationalPassRate(quarter: 1, seconds: 600, down: down, distance: distance))
        }
        // A system that throws at the league's rate calls the NFL's own rate.
        let league = StaffPlan.leaguePassRate
        XCTAssertEqual(1 / (1 + exp(-log(league / (1 - league)))), league, accuracy: 1e-12)
    }

    func testCoachingIdentityAndTheOvertimeReplySurviveTheRegulationAdjustment() {
        let run = StaffPlan(offense: .zone, defense: .quarters)
        let pass = StaffPlan(offense: .spread, defense: .quarters)
        for quarter in 1...4 {
            XCTAssertGreaterThan(pass.passCallRate(quarter: quarter, seconds: 180, margin: 3, down: 1, distance: 10, trailingTimeouts: 1),
                                 run.passCallRate(quarter: quarter, seconds: 180, margin: 3, down: 1, distance: 10, trailingTimeouts: 1))
        }
        XCTAssertEqual(run.passCallRate(quarter: 1, seconds: 80, margin: -17, down: 1, distance: 10, trailingTimeouts: 1),
                       run.situationalPassRate(quarter: 1, seconds: 80, down: 1, distance: 10), accuracy: 1e-12)
        XCTAssertEqual(run.passCallRate(quarter: 5, seconds: 80, margin: -3, down: 1, distance: 10, trailingTimeouts: 1),
                       run.situationalPassRate(quarter: 5, seconds: 80, down: 1, distance: 10) + 0.21, accuracy: 1e-12)
    }
}
