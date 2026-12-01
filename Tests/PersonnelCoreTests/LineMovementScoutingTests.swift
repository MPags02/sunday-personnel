import XCTest
@testable import PersonnelCore

final class LineMovementScoutingTests: XCTestCase {
    func testAReachChartUsesTypicalGuardMovementButStillAllowsAnAthleticException() throws {
        var career = try Career.firstAppointment(seed: 88_328)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let role = PlayerRole.options(at: .og)[1]
        let prospect = try XCTUnwrap(career.draft?.board.first { $0.athlete.name == "Samir Acosta" })
        let chart = try XCTUnwrap(prospect.assignment(for: role))
        XCTAssertEqual(chart.reps, 20)
        func movement(_ game: Career) throws -> ScoutedRating {
            let current = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
            return try XCTUnwrap(current.individualRatings(observer: club).first { $0.label == "Movement speed" })
        }
        XCTAssertNil(try movement(career).low)
        var workout = career
        try workout.scout(prospect.id, method: .workout)
        let drill = try movement(workout)
        XCTAssertEqual(drill.evidence, "Position workout")
        try career.scout(prospect.id, method: .film, roleName: role.name)
        let filmed = try movement(career)
        XCTAssertEqual(filmed.low, 42)
        XCTAssertEqual(filmed.high, 64)
        XCTAssertTrue(filmed.evidence.contains("20 reps"))
        try career.scout(prospect.id, method: .workout)
        let both = try movement(career)
        XCTAssertLessThan(try XCTUnwrap(both.high) - XCTUnwrap(both.low), 22)
        XCTAssertTrue(both.evidence.contains(drill.evidence))
        XCTAssertEqual(Position.dt.typicalSpeedAdjustment, Position.og.typicalSpeedAdjustment)
        XCTAssertEqual(Position.edge.typicalSpeedAdjustment, 0)
    }
}
