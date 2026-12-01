import XCTest
@testable import PersonnelCore

final class DraftGrowthOutlookTests: XCTestCase {
    func testGrowthUsesPublicComparisonsAndTheSkillActuallyScouted() throws {
        let wideout = try XCTUnwrap(DraftGrowthOutlook(position: .wr, age: 24, publicRank: 110))
        let hands = ScoutedRating(id: PersonnelSkill.hands.rawValue, label: "Catching", low: 63, high: 81, evidence: "Film")
        XCTAssertEqual(wideout.estimate(for: hands), "+1 to +4")
        let younger = try XCTUnwrap(DraftGrowthOutlook(position: .wr, age: 21, publicRank: 110))
        XCTAssertEqual(younger.estimate(for: hands), "+1 to +3")
        let footspeed = ScoutedRating(id: PersonnelSkill.speed.rawValue, label: "Speed", low: 51, high: 71, evidence: "Workout")
        XCTAssertEqual(wideout.estimate(for: footspeed), "+1 to +2")
    }

    func testAnEliteFiledRatingLimitsHeadroomWithoutRevealingTheTrueValue() throws {
        let tackle = try XCTUnwrap(DraftGrowthOutlook(position: .ot, age: 22, publicRank: 30))
        func rating(_ low: Int?, _ high: Int?) -> ScoutedRating {
            ScoutedRating(id: PersonnelSkill.technique.rawValue, label: "Hand technique", low: low, high: high, evidence: "Film")
        }
        XCTAssertEqual(tackle.estimate(for: rating(60, 73)), "+3 to +7")
        XCTAssertEqual(tackle.estimate(for: rating(97, 99)), "0 to +2")
        XCTAssertEqual(tackle.estimate(for: rating(99, 99)), "Usually steady")
        XCTAssertNil(tackle.estimate(for: rating(nil, nil)))
    }

    func testAnUnsupportedComparisonLeavesTheCurrentReportAlone() {
        XCTAssertNil(DraftGrowthOutlook(position: .k, age: 22, publicRank: 185))
        XCTAssertNil(DraftGrowthOutlook(position: .lb, age: 26, publicRank: 76))
        XCTAssertNil(DraftGrowthOutlook(position: .qb, age: 22, publicRank: nil))
    }
}
