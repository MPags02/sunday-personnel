import XCTest
@testable import PersonnelCore

final class LineMovementScoutingTests: XCTestCase {
    func testAReachChartUsesTypicalGuardMovementButStillAllowsAnAthleticException() throws {
        // Replay the Blue Ridge scout's filed inputs independently of future league generation.
        let skills = Skills(power: 75, speed: 35, technique: 69, awareness: 69, hands: 69, stamina: 75)
        let guardPlayer = Athlete(id: 3_027_255, name: "Samir Acosta", position: .og, age: 24,
                                  skills: skills, style: Tendencies(vertical: 0.56, risk: 0.43, patience: 0.40))
        let chart = CollegeAssignment(roleName: "Movement blocker", unit: "reach blocks", reps: 20,
                                     wins: 11, primaryWins: 9, supportingWins: 15)
        var prospect = Prospect(athlete: guardPlayer, school: "Delta Grove", collegeSnaps: 0, collegeNote: "",
                                collegeAssignments: [chart])
        let film = ScoutVisit(method: .film, year: 2026, week: 1, source: "Eli Myers", finding: "",
                              weight: 112, roleName: chart.roleName, observingClub: 24)
        let workout = ScoutVisit(method: .workout, year: 2026, week: 2, source: "Mitchell Alexander",
                                 finding: "", weight: 104, observingClub: 24)
        func movement() throws -> ScoutedRating {
            try XCTUnwrap(prospect.individualRatings(observer: 24).first { $0.label == "Movement speed" })
        }
        XCTAssertNil(try movement().low)
        prospect.visits = [workout]
        let drill = try movement()
        XCTAssertEqual(drill.evidence, "Position workout")
        prospect.visits = [film]
        let filmed = try movement()
        XCTAssertEqual(filmed.low, 42)
        XCTAssertEqual(filmed.high, 64)
        XCTAssertTrue(filmed.evidence.contains("20 reps"))
        prospect.visits.append(workout)
        let both = try movement()
        XCTAssertEqual(both.low, 35)
        XCTAssertEqual(both.high, 53)
        XCTAssertTrue(both.evidence.contains(drill.evidence))
        XCTAssertEqual(Position.dt.typicalSpeedAdjustment, Position.og.typicalSpeedAdjustment)
        XCTAssertEqual(Position.edge.typicalSpeedAdjustment, 0)
    }
}
