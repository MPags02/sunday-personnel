import XCTest
@testable import PersonnelCore

final class ScoutExerciseFindingTests: XCTestCase {
    func testOverlappingRecognitionAndWorkoutsDoNotDiscloseHiddenTraitOrdering() throws {
        var career = Career(seed: 69347)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        for (name, method, expected) in [
            ("Mitchell Reese", ScoutMethod.interview, "His answer left the adjustment unclear."),
            ("Marcel Norris", .interview, "His answer left the adjustment unclear."),
            ("Sebastian Avery", .workout, "Showed both speed and strength."),
            ("Jason Avery", .workout, "Speed and strength were both concerns.")
        ] {
            var game = career
            let prospect = try XCTUnwrap(game.draft?.board.first { $0.athlete.name == name })
            XCTAssertFalse(prospect.observation(from: method).contains(expected))
            try game.scout(prospect.id, method: method)
            let result = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
            let visit = try XCTUnwrap(result.visits.first)
            XCTAssertEqual(visit.finding, expected, name)
            XCTAssertEqual(result.observation(from: method), expected)
            XCTAssertEqual(result.observation(from: .film), "No film study yet.")
            let archived = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(result))
            XCTAssertEqual(archived.visits, result.visits)
            XCTAssertEqual(archived.observation(from: method), expected)
        }
    }

    func testTheSameFiledRangesHaveTheSameMeaningForEverySource() throws {
        func skill(_ id: PersonnelSkill, _ label: String, _ low: Int, _ high: Int) -> ScoutedRating {
            .init(id: id.rawValue, label: label, low: low, high: high, evidence: "Position workout")
        }
        let speed = skill(.speed, "Closing speed", 80, 88)
        let strength = skill(.power, "Play strength", 50, 60)
        let edge = try XCTUnwrap(ScoutingExercise.finding(method: .workout, position: .edge, ratings: [speed, strength]))
        XCTAssertEqual(edge.finding, "Closing speed stood out more than strength.")
        XCTAssertEqual(edge.signal, 84)
        for position: Position in [.qb, .k, .p] {
            let uncertain = skill(.power, "Strength", 62, 82)
            let exercise = try XCTUnwrap(ScoutingExercise.finding(method: .workout, position: position, ratings: [uncertain]))
            XCTAssertTrue(exercise.finding.contains("unclear"))
        }
        for (low, high, expected) in [(72, 90, ScoutInterviewResponse.recognized), (36, 60, .prompted), (64, 84, .unresolved)] {
            let awareness = skill(.awareness, "Play recognition", low, high)
            let answer = try XCTUnwrap(ScoutingExercise.finding(method: .interview, position: .lb, ratings: [awareness]))
            XCTAssertEqual(answer.finding, expected.rawValue)
        }
        XCTAssertNil(ScoutingExercise.finding(method: .workout, position: .k, ratings: []))
    }

    func testHistoricVisitWordsAreNotRewrittenAfterLoading() throws {
        var career = Career(seed: 69347)
        try career.acceptJob(XCTUnwrap(career.openings.first))
        var prospect = try XCTUnwrap(career.draft?.board.first)
        let historic = ScoutVisit(method: .workout, year: 2026, week: 1, source: "Original scout",
                                  finding: "Power held up across repeated drills.", weight: 140, gradeAdjustment: 3)
        prospect.visits = [historic]
        let restored = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(prospect))
        XCTAssertEqual(restored.observation(from: .workout), historic.finding)
        XCTAssertEqual(restored.visits.first, historic)
    }
}
