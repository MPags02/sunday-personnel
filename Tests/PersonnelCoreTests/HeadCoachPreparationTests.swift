import Foundation
import XCTest
@testable import PersonnelCore

final class HeadCoachPreparationTests: XCTestCase {
    func testOffensiveTeachingUsesBothCoachesAndPreservesTheCaller() throws {
        let base = Career(seed: 48_929)
        let headIndex = try XCTUnwrap(base.staffOffice?.staffs[0].firstIndex { $0.role == .head })
        let coordinatorIndex = try XCTUnwrap(base.staffOffice?.staffs[0].firstIndex { $0.role == .offense })
        for headCalls in [false, true] {
            var league = base
            league.staffOffice?.staffs[0][headIndex].callsOffense = headCalls
            let caller = headCalls ? headIndex : coordinatorIndex
            let assistant = headCalls ? coordinatorIndex : headIndex
            league.staffOffice?.staffs[0][caller].teaching = 70
            league.staffOffice?.staffs[0][assistant].teaching = 46
            league.refreshScheme(0)
            league.clubs[0].plan.offensiveFamiliarity = 0.4
            league.clubs[1].plan.offensiveFamiliarity = 0.4
            var stronger = league
            stronger.staffOffice?.staffs[0][assistant].teaching = 94
            league.practiceInstalledSchemes(for: [0])
            stronger.practiceInstalledSchemes(for: [0])
            XCTAssertGreaterThan(stronger.clubs[0].plan.offensiveFamiliarity ?? 0, league.clubs[0].plan.offensiveFamiliarity ?? 0)
            XCTAssertEqual(league.clubs[0].plan.offense, stronger.clubs[0].plan.offense)
            XCTAssertEqual(league.clubs[0].plan.defensiveFamiliarity, stronger.clubs[0].plan.defensiveFamiliarity)
            XCTAssertEqual(stronger.clubs[1].plan.offensiveFamiliarity, 0.4)
            stronger.clubs[0].plan.offensiveFamiliarity = 0.99
            stronger.practiceInstalledSchemes(for: [0])
            XCTAssertEqual(stronger.clubs[0].plan.offensiveFamiliarity, 1)
        }
    }

    func testDelegatingHeadsAdaptabilityAffectsBothSidesOfTheSameFourthDownPreference() throws {
        var career = Career(seed: 48_930)
        let index = try XCTUnwrap(career.staffOffice?.staffs[0].firstIndex { $0.role == .head })
        career.staffOffice?.staffs[0][index].callsOffense = false
        career.staffOffice?.staffs[0][index].adaptation = 46
        career.refreshScheme(0)
        let tentative = career.weeklyPlan(for: 0, against: 1).team.plan
        career.staffOffice?.staffs[0][index].adaptation = 94
        let decisive = career.weeklyPlan(for: 0, against: 1).team.plan
        XCTAssertEqual(tentative.offense, decisive.offense)
        XCTAssertEqual(tentative.fourthDownWillingness, decisive.fourthDownWillingness)
        XCTAssertGreaterThan(decisive.fourthDownChoiceProbability(0.7), tentative.fourthDownChoiceProbability(0.7))
        XCTAssertLessThan(decisive.fourthDownChoiceProbability(0.3), tentative.fourthDownChoiceProbability(0.3))
        XCTAssertEqual(decisive.fourthDownChoiceProbability(0.5), 0.5)
        let legacy = StaffPlan(offense: .quick, defense: .press)
        let data = try PropertyListEncoder().encode(legacy)
        let reopened = try PropertyListDecoder().decode(StaffPlan.self, from: data)
        XCTAssertEqual(reopened.fourthDownChoiceProbability(0.7), 0.7)
    }

    func testHeadAndDefensiveCoordinatorEvaluateObservedTendenciesAtDifferentStrengths() throws {
        var career = Career(seed: 48_931)
        let head = try XCTUnwrap(career.staffOffice?.staffs[0].firstIndex { $0.role == .head })
        let coordinator = try XCTUnwrap(career.staffOffice?.staffs[0].firstIndex { $0.role == .defense })
        career.staffOffice?.staffs[0][head].callsOffense = false
        let first = OffensiveCallFilm.firstDown(twoTightEnds: true)
        let second = OffensiveCallFilm.situation(down: 2, distance: 10, twoTightEnds: true)
        typealias Count = OffensiveCallFilm.Count
        career.callFilm = [
            1: OffensiveCallFilm(year: career.year, calls: [first: Count(passes: 20, plays: 40), second: Count(passes: 5, plays: 6)]),
            2: OffensiveCallFilm(year: career.year, calls: [first: Count(passes: 20, plays: 40), second: Count(passes: 40, plays: 100)]),
        ]
        career.staffOffice?.staffs[0][head].evaluation = 46
        career.staffOffice?.staffs[0][coordinator].evaluation = 46
        let little = career.weeklyPlan(for: 0, against: 1).team.plan
        career.staffOffice?.staffs[0][head].evaluation = 94
        let more = career.weeklyPlan(for: 0, against: 1).team.plan
        career.staffOffice?.staffs[0][coordinator].evaluation = 94
        let most = career.weeklyPlan(for: 0, against: 1).team.plan
        XCTAssertGreaterThan(try XCTUnwrap(more.opponentPassingDowns?[second]), try XCTUnwrap(little.opponentPassingDowns?[second]))
        XCTAssertGreaterThan(try XCTUnwrap(most.opponentPassingDowns?[second]), try XCTUnwrap(more.opponentPassingDowns?[second]))
        XCTAssertEqual(little.opponentRead, most.opponentRead)
        career.callFilm = nil
        XCTAssertNil(career.weeklyPlan(for: 0, against: 1).team.plan.opponentPassingDowns)
    }
}
