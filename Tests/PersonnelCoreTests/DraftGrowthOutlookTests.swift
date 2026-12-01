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
        XCTAssertNil(DraftGrowthOutlook(position: .lb, age: 26, publicRank: 76))
        XCTAssertNil(DraftGrowthOutlook(position: .qb, age: 22, publicRank: nil))
    }

    func testSpecialistOutlookUsesOnlyTheObservedKickSkills() throws {
        for position in [Position.k, .p] {
            let outlook = try XCTUnwrap(DraftGrowthOutlook(position: position, age: 22, publicRank: 164))
            func rating(_ skill: PersonnelSkill, low: Int? = 55, high: Int? = 85) -> ScoutedRating {
                ScoutedRating(id: skill.rawValue, label: "Observed skill", low: low, high: high, evidence: "Film")
            }
            XCTAssertEqual(outlook.estimate(for: rating(.power)), "+2 to +3")
            XCTAssertEqual(outlook.estimate(for: rating(.technique)), "+4 to +9")
            let middle = try XCTUnwrap(DraftGrowthOutlook(position: position, age: 22, publicRank: 226))
            XCTAssertEqual(middle.estimate(for: rating(.power)), "0 to +2")
            XCTAssertEqual(middle.estimate(for: rating(.technique)), "+1 to +5")
            let late = try XCTUnwrap(DraftGrowthOutlook(position: position, age: 22, publicRank: 275))
            XCTAssertEqual(late.estimate(for: rating(.power)), "Usually steady")
            XCTAssertEqual(late.estimate(for: rating(.technique)), "0 to +1")
            // Adjacent players on either side of the final selection share a comparison.
            let lastSelection = try XCTUnwrap(DraftGrowthOutlook(position: position, age: 22, publicRank: 224))
            let next = try XCTUnwrap(DraftGrowthOutlook(position: position, age: 22, publicRank: 225))
            XCTAssertEqual(lastSelection.estimate(for: rating(.technique)), next.estimate(for: rating(.technique)))
            XCTAssertNil(outlook.estimate(for: rating(.awareness)))
            XCTAssertNil(outlook.estimate(for: rating(.power, low: nil, high: nil)))
            XCTAssertEqual(outlook.estimate(for: rating(.technique, low: 99, high: 99)), "Usually steady")
        }
    }

    func testVeteranSpecialistFilmAndAgeNeverRevealHisHiddenRatings() throws {
        var game = Career(seed: 38_719)
        let club = game.clubs[0]
        var kicker = try XCTUnwrap(club.depth(at: .k).first)
        var punter = try XCTUnwrap(club.depth(at: .p).first)
        kicker.age = 35
        punter.age = 29
        XCTAssertNil(game.specialistMarketOutlook(for: kicker))
        game.market?.phase = .freeAgency
        game.statistics = [:]
        game.market?.lastSeason[kicker.id] = PlayerLine()
        game.market?.lastSeason[punter.id] = PlayerLine()
        game.playerHistory = nil
        XCTAssertEqual(game.specialistMarketOutlook(for: kicker), "No recent field-goal attempts to project from.")
        XCTAssertEqual(game.specialistMarketOutlook(for: punter), "No recent punts to project from.")
        game.market?.lastSeason[kicker.id]?.fieldGoalAttempts = 27
        game.market?.lastSeason[punter.id]?.punting = PuntingLine()
        game.market?.lastSeason[punter.id]?.punting?.punts = 48
        let outlook = try XCTUnwrap(game.specialistMarketOutlook(for: kicker))
        XCTAssertTrue(outlook.contains("if they keep playing"))
        kicker.skills.power = 95
        XCTAssertEqual(game.specialistMarketOutlook(for: kicker), outlook)
        XCTAssertEqual(game.specialistMarketOutlook(for: punter), "No reliable projection for distance or placement.")
        XCTAssertNil(game.specialistMarketOutlook(for: try XCTUnwrap(club.depth(at: .qb).first)))
    }
}
