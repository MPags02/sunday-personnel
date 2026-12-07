import XCTest
@testable import PersonnelCore

final class RunGameFormTests: XCTestCase {
    func testTheCallerThrowsMoreAfterFailingRunsAndRunsMoreAfterWorkingOnes() {
        let coach = StaffPlan(offense: .spread, defense: .quarters)
        func rate(_ form: RunForm) -> Double {
            coach.passCallRate(quarter: 2, seconds: 600, margin: 0, down: 1, distance: 10, trailingTimeouts: 3, runForm: form)
        }
        let usual = rate(RunForm())
        XCTAssertEqual(rate(RunForm(carries: 8, yards: Int(8 * RunGameForm.leagueYardsPerCarry))), usual, accuracy: 0.004)
        XCTAssertGreaterThan(rate(RunForm(carries: 12, yards: 20)), usual)
        XCTAssertLessThan(rate(RunForm(carries: 12, yards: 80)), usual)
        // More failing carries are more evidence than a few.
        XCTAssertGreaterThan(rate(RunForm(carries: 16, yards: 24)), rate(RunForm(carries: 4, yards: 6)))
        // A more adaptable coordinator answers the run game more.
        var quick = coach, slow = coach
        quick.adaptation = 0.9
        slow.adaptation = 0.1
        func lean(_ plan: StaffPlan) -> Double {
            plan.passCallRate(quarter: 2, seconds: 600, margin: 0, down: 1, distance: 10, trailingTimeouts: 3,
                              runForm: RunForm(carries: 12, yards: 20))
        }
        XCTAssertGreaterThan(lean(quick), lean(slow))
        // Before the first carry there is nothing to answer.
        XCTAssertEqual(RunGameForm.passLean(RunForm(), adaptation: 0.5), 0)
    }

    func testTheStaffGivesMoreSeriesToTheBackWhoHasBeenProducing() throws {
        let clubs = Career(seed: 80711).clubs
        let roster = try AvailableRoster(clubs[3])
        let backs = try XCTUnwrap(roster.byPosition[.rb])
        XCTAssertGreaterThanOrEqual(backs.count, 2)
        let lead = backs[0].id, relief = backs[1].id
        // Both backs have already worked in this game, so the staff weighs the relief back for the series.
        let work = [lead: BackfieldWorkload(touches: 3, stamina: 80), relief: BackfieldWorkload(touches: 1, stamina: 80)]
        func reliefSeries(_ form: [Int: RunForm]?) -> Int {
            (0..<400).filter {
                roster.backToStartSeries(wear: [:], work: work, draw: (Double($0) + 0.5) / 400, form: form) == relief
            }.count
        }
        let usual = reliefSeries(nil)
        let even = reliefSeries([lead: RunForm(carries: 120, yards: 516), relief: RunForm(carries: 60, yards: 258)])
        let struggling = reliefSeries([lead: RunForm(carries: 120, yards: 348), relief: RunForm(carries: 60, yards: 294)])
        let thriving = reliefSeries([lead: RunForm(carries: 120, yards: 660), relief: RunForm(carries: 60, yards: 222)])
        XCTAssertEqual(even, usual)
        XCTAssertGreaterThan(struggling, usual)
        XCTAssertLessThan(thriving, usual)
        // The lead back keeps most of the work when the gap is only a few carries.
        XCTAssertLessThan(reliefSeries([lead: RunForm(carries: 3, yards: 2), relief: RunForm(carries: 2, yards: 15)]), struggling)
    }
}
