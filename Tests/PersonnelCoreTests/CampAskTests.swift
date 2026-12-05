import XCTest
@testable import PersonnelCore

/// #410: a veteran still unsigned in training camp lowers his ask in even dollar steps after each exhibition, from the
/// camp ask the spring rounds and draft left him to backup pay, which he reaches before the last camp recruitment round.
final class CampAskTests: XCTestCase {
    private let backup = Double(LeagueMarket.backupPay)

    /// Week one of camp after seven spring rounds and the draft, with every spring free agent still unsigned.
    private func camp(seed: UInt64 = 6184) throws -> (game: Career, club: Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        game.market?.round = 7
        game.market?.newsYear = game.year + 1
        game.campGamesPlayed = 0
        return (game, club)
    }

    /// The share of his estimate an unsigned veteran asks when camp opens.
    private let campShare = LeagueMarket.askShare(stage: LeagueMarket.springMarketRounds + 3)

    private func freeAgent(_ game: Career, club: Int, where test: (Double) -> Bool) -> Athlete? {
        (game.market?.freeAgents ?? []).filter { test(Double(game.agentEvaluation(of: $0, for: club).estimate)) }
            .max { a, b in
                let left = game.agentEvaluation(of: a, for: club).estimate, right = game.agentEvaluation(of: b, for: club).estimate
                return left == right ? a.id > b.id : left < right
            }
    }

    func testTheCampAskFallsByEvenStepsToBackupPayBeforeTheLastCampRound() throws {
        var (game, club) = try camp()
        let veteran = try XCTUnwrap(freeAgent(game, club: club) { self.campShare * $0 > 4 * self.backup })
        var targets: [Double] = []
        for played in 0...MedicalCalendar.exhibitions {
            game.campGamesPlayed = played
            let value = game.agentEvaluation(of: veteran, for: club)
            let start = campShare * Double(value.estimate)
            let target = game.market!.acceptanceTarget(for: value)
            let fall = min(1, Double(played) / Double(MedicalCalendar.exhibitions - 1))
            XCTAssertEqual(target, start - (start - backup) * fall, accuracy: 0.001, "after exhibition \(played)")
            targets.append(target)
        }
        XCTAssertEqual(targets[0] - targets[1], targets[1] - targets[2], accuracy: 1, "the same dollar step each exhibition")
        XCTAssertGreaterThan(targets[1], backup)
        for played in (MedicalCalendar.exhibitions - 1)...MedicalCalendar.exhibitions {
            XCTAssertEqual(targets[played], backup, accuracy: 0.001, "after exhibition \(played)")
        }
    }

    func testAVeteranAtBackupPayTakesAOneYearBackupDealHeTurnedDownWhenCampOpened() throws {
        var (game, club) = try camp()
        let veteran = try XCTUnwrap(freeAgent(game, club: club) { self.campShare * $0 > 4 * self.backup })
        let deal = try Deal(annual: LeagueMarket.backupPay, years: 1, guaranteed: 0, shape: .even)
        let opening = game.agentEvaluation(of: veteran, for: club)
        XCTAssertLessThan(Evaluation.appeal(of: deal, to: veteran, club: game.clubs[club], value: opening),
                          game.market!.acceptanceTarget(for: opening))
        game.campGamesPlayed = MedicalCalendar.exhibitions - 1
        let late = game.agentEvaluation(of: veteran, for: club)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: deal, to: veteran, club: game.clubs[club], value: late),
                                    game.market!.acceptanceTarget(for: late))
    }

    func testAVeteranAskingLessThanBackupPayKeepsHisAsk() throws {
        var (game, club) = try camp()
        let cheap = try XCTUnwrap(freeAgent(game, club: club) { self.campShare * $0 < self.backup })
        for played in 0...MedicalCalendar.exhibitions {
            game.campGamesPlayed = played
            let value = game.agentEvaluation(of: cheap, for: club)
            XCTAssertEqual(game.market!.acceptanceTarget(for: value), campShare * Double(value.estimate), accuracy: 0.001,
                           "after exhibition \(played)")
        }
    }

    func testAPlayerUnderContractHasNoCampAsk() throws {
        let (game, club) = try camp()
        let signed = try XCTUnwrap(game.clubs[club].players.first { game.market?.contracts[$0.id] != nil })
        XCTAssertNil(game.evaluation(of: signed, for: club).campAskFall)
        XCTAssertNil(game.agentEvaluation(of: signed, for: club).campAskFall)
    }

    func testBackupPayIsAboveTheMinimumSoTheSeasonStillLowersIt() {
        XCTAssertGreaterThan(LeagueMarket.backupPay, LeagueMarket.minimumSalary)
    }
}
