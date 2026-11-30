import XCTest
@testable import PersonnelCore

final class FundedRetentionTests: XCTestCase {
    func testFindsLeastAffordableIncreaseWithoutChangingGuaranteeOrTerm() throws {
        let game = Career(seed: 76411)
        let club = game.clubs[17]
        let player = try XCTUnwrap(club.depth(at: .qb).first)
        let value = game.evaluation(of: player, for: club.id)
        let counter = try Deal(annual: 34_500, years: 3, guaranteed: 74_520, shape: .front)
        let room = [36_634, 134_900, 180_440]
        let target = Evaluation.appeal(of: counter, to: player, club: club, value: value)
        XCTAssertGreaterThan(counter.current, room[0])
        let offer = try XCTUnwrap(Evaluation.fundedRetentionTerms(counter, player: player, club: club, value: value,
                                                                 target: target, maximumAnnual: 49_904, room: room))
        XCTAssertEqual(offer.years, counter.years)
        XCTAssertEqual(offer.guaranteed, counter.guaranteed)
        XCTAssertGreaterThan(offer.originalAnnual, counter.originalAnnual)
        XCTAssertTrue(zip(offer.salaries, room).allSatisfy { $0.0 <= $0.1 })
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: offer, to: player, club: club, value: value), target)
        // A GM can check every earlier negotiation increment, including the original total.
        for annual in stride(from: counter.originalAnnual, to: offer.originalAnnual, by: 50) {
            for shape in SalaryShape.allCases {
                let trial = try Deal(annual: annual, years: counter.years, guaranteed: counter.guaranteed, shape: shape)
                if zip(trial.salaries, room).allSatisfy({ $0.0 <= $0.1 }) {
                    XCTAssertLessThan(Evaluation.appeal(of: trial, to: player, club: club, value: value), target)
                }
            }
        }
        let exact = try XCTUnwrap(Evaluation.fundedRetentionTerms(counter, player: player, club: club, value: value,
                                                                 target: target, maximumAnnual: 49_904, room: [50_000, 50_000, 50_000]))
        XCTAssertEqual(exact, counter)
    }

    func testUnacceptableOrUnfundableAlternativesLeaveThePlayerFree() throws {
        let game = Career(seed: 76411), club = game.clubs[15]
        let player = try XCTUnwrap(club.depth(at: .qb).first)
        let value = game.evaluation(of: player, for: club.id)
        let counter = try Deal(annual: 38_700, years: 3, guaranteed: 83_592, shape: .front)
        let target = Evaluation.appeal(of: counter, to: player, club: club, value: value)
        XCTAssertNil(Evaluation.fundedRetentionTerms(counter, player: player, club: club, value: value, target: target,
                                                     maximumAnnual: 52_878, room: [23_298, 50_964, 117_233]))
        // Other schedules fit the cap, but the player's price exceeds the club's limit.
        XCTAssertNil(Evaluation.fundedRetentionTerms(counter, player: player, club: club, value: value, target: target,
                                                     maximumAnnual: counter.originalAnnual, room: [40_000, 90_000, 90_000]))
        XCTAssertNil(Evaluation.fundedRetentionTerms(counter, player: player, club: club, value: value, target: target,
                                                     maximumAnnual: counter.originalAnnual - 1, room: [90_000, 90_000, 90_000]))
        let single = try Deal(annual: 27_000, years: 1, guaranteed: 27_000, shape: .even)
        XCTAssertNil(Evaluation.fundedRetentionTerms(single, player: player, club: club, value: value, target: target,
                                                     maximumAnnual: 40_000, room: [26_999]))
    }
}
