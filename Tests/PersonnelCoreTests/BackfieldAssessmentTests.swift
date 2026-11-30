import XCTest
@testable import PersonnelCore

final class BackfieldAssessmentTests: XCTestCase {
    func testScoutsCanDistinguishPassingDownStrengthsWithinTheSameCoachingAssignment() throws {
        let career = Career(seed: 42611)
        let club = career.clubs[16]
        var back = try XCTUnwrap(club.depth(at: .rb).first)
        let assignment = PlayerRole.preferred(at: .rb, in: club.plan).name
        back.style.patience = 0.15
        back.skills.hands = 94
        back.skills.power = 45
        back.skills.technique = 48
        back.skills.awareness = 50
        XCTAssertEqual(career.backfieldAssessment(for: back, observer: club.id), "Hits the first crease · checkdown option")
        back.style.patience = 0.90
        back.skills.hands = 46
        back.skills.power = 90
        back.skills.technique = 92
        back.skills.awareness = 94
        XCTAssertEqual(career.backfieldAssessment(for: back, observer: club.id), "Waits for the cutback · pass protection")
        XCTAssertEqual(PlayerRole.preferred(at: .rb, in: club.plan).name, assignment)
        XCTAssertNil(career.backfieldAssessment(for: club.depth(at: .qb)[0], observer: club.id))
    }
}
