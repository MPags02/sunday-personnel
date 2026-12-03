import XCTest
@testable import PersonnelCore

/// A quarterback's legs count in his overall once his speed is above the engine's neutral 70 (#248).
final class QuarterbackOverallTests: XCTestCase {
    private func passer(speed: Double) -> Skills {
        Skills(power: 74, speed: speed, technique: 72, awareness: 70, hands: 50, stamina: 70)
    }

    func testPocketPassersKeepTheirPassingOverall() {
        let passing = 72 * 0.42 + 70 * 0.33 + 74 * 0.25
        for speed in [40.0, 55, 70] {
            XCTAssertEqual(passer(speed: speed).grade(at: .qb), passing, accuracy: 1e-9)
        }
    }

    func testSpeedAboveSeventyRaisesTheOverallAndStopsAtTheTop() {
        let pocket = passer(speed: 70).grade(at: .qb)
        let runner = passer(speed: 92).grade(at: .qb)
        XCTAssertEqual(runner - pocket, 22 * Skills.quarterbackRushingWeight, accuracy: 1e-9)
        let elite = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 50, stamina: 90)
        XCTAssertEqual(elite.grade(at: .qb), 99)
    }

    func testOtherPositionsIgnoreTheQuarterbackRushingTerm() {
        let skills = passer(speed: 95)
        XCTAssertEqual(skills.grade(at: .rb), 95 * 0.3 + 50 * 0.3 + 72 * 0.25 + 70 * 0.15, accuracy: 1e-9)
    }
}
