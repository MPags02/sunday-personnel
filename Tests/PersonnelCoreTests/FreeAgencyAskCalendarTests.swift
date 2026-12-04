import XCTest
@testable import PersonnelCore

/// #9, #10: an unsigned player's ask falls by the same step through every period of free agency (each spring round, the
/// draft and camp), and once the opening round has passed he will take a short deal to return to the market.
final class FreeAgencyAskCalendarTests: XCTestCase {
    private func spring(seed: UInt64 = 6184) throws -> (game: Career, club: Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .freeAgency
        game.market?.newsYear = game.year + 1
        return (game, club)
    }

    private func share(_ game: Career, _ player: Athlete, club: Int) -> Double {
        let value = game.agentEvaluation(of: player, for: club)
        return game.market!.acceptanceTarget(for: value) / Double(value.estimate)
    }

    func testEachPeriodOfFreeAgencyLowersTheAskByTheSameStep() throws {
        var (game, club) = try spring()
        let player = try XCTUnwrap(game.market?.freeAgents.first)
        var shares: [Double] = []
        for round in 1...6 {
            game.market?.round = round
            shares.append(share(game, player, club: club))
        }
        game.market?.phase = .draft
        shares.append(share(game, player, club: club))
        game.market?.phase = .camp
        shares.append(share(game, player, club: club))
        XCTAssertEqual(shares[0], 0.84, accuracy: 0.0001, "the opening round asks what it always has")
        for i in 1..<shares.count {
            XCTAssertEqual(shares[i - 1] - shares[i], 0.07, accuracy: 0.0001, "period \(i + 1)")
        }
        XCTAssertLessThan(shares.last!, 0.58, "camp falls below the former spring floor")
        XCTAssertEqual(shares.last! - 0.07, LeagueMarket.askShare(stage: LeagueMarket.seasonOpeningStage), accuracy: 0.0001,
                       "the season opens one more step down")
    }

    func testStartingTheDraftEarlyStillMovesTheAskPastTheSpringCalendar() throws {
        var (early, club) = try spring()
        let player = try XCTUnwrap(early.market?.freeAgents.first)
        var full = early
        early.market?.round = 2
        full.market?.round = LeagueMarket.springMarketRounds
        for phase in [LeaguePhase.draft, .camp] {
            early.market?.phase = phase
            full.market?.phase = phase
            XCTAssertEqual(share(early, player, club: club), share(full, player, club: club), accuracy: 0.0001, phase.rawValue)
        }
    }

    func testAVeteranUnsignedPastTheOpeningRoundValuesAShortDealToReturnToTheMarket() throws {
        var (game, club) = try spring()
        let veteran = try XCTUnwrap(game.market?.freeAgents.first { $0.age >= 31 })
        let oneYear = try Deal(annual: 4_000, years: 1, guaranteed: 4_000, shape: .even)
        let threeYears = try Deal(annual: 4_000, years: 3, guaranteed: 12_000, shape: .even)
        game.market?.round = 1
        let opening = game.agentEvaluation(of: veteran, for: club)
        XCTAssertFalse(opening.provingYear)
        game.market?.round = 2
        let later = game.agentEvaluation(of: veteran, for: club)
        XCTAssertTrue(later.provingYear)
        XCTAssertEqual(later.estimate, opening.estimate)
        let clubSide = game.clubs[club]
        XCTAssertGreaterThan(Evaluation.appeal(of: oneYear, to: veteran, club: clubSide, value: later),
                             Evaluation.appeal(of: oneYear, to: veteran, club: clubSide, value: opening),
                             "a one-year deal now also buys his return to the market")
        XCTAssertEqual(Evaluation.appeal(of: threeYears, to: veteran, club: clubSide, value: later),
                       Evaluation.appeal(of: threeYears, to: veteran, club: clubSide, value: opening), accuracy: 0.0001,
                       "a three-year deal is valued as before")
    }

    func testAPlayerUnderContractIsNotOnAProvingYear() throws {
        var (game, club) = try spring()
        game.market?.round = 4
        let signed = try XCTUnwrap(game.clubs[club].players.first { game.market?.contracts[$0.id] != nil })
        XCTAssertFalse(game.agentEvaluation(of: signed, for: club).provingYear)
    }
}
