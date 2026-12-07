import XCTest
@testable import PersonnelCore

/// #417: visible player morale from playing time, club results and pay, and what it moves.
final class PlayerMoraleTests: XCTestCase {
    private func offseason(seed: UInt64 = 64511, records: [Int: (wins: Int, losses: Int)] = [:]) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        game.week = 23
        var table = Standings.table(game.schedule)
        for (id, record) in records {
            table[id].wins = record.wins
            table[id].losses = record.losses
            table[id].ties = 0
        }
        game.history = [SeasonFinish(year: game.year, champion: 30, runnerUp: 31, standings: table)]
        return (game, club)
    }

    private func priorities(role: Double = 0.5, winning: Double = 0.5, money: Double = 0.5) -> ContractPriorities {
        ContractPriorities(money: money, security: 0.5, winning: winning, role: role, loyalty: 0.3)
    }

    func testEveryRosteredPlayerShowsAMoraleAndFreeAgentsShowNone() throws {
        let (game, _) = try offseason()
        var seen = Set<MoraleLevel>()
        for club in game.clubs.prefix(8) {
            for p in club.players {
                let morale = try XCTUnwrap(game.morale(of: p))
                XCTAssertTrue((-1...1).contains(morale.score))
                XCTAssertTrue(morale.summary.hasPrefix(morale.level.label))
                XCTAssertFalse(morale.summary.contains("\u{2014}"))
                seen.insert(morale.level)
            }
        }
        XCTAssertGreaterThanOrEqual(seen.count, 3, "Morale varies across a league")
        if let free = game.market?.freeAgents.first { XCTAssertNil(game.morale(of: free)) }
    }

    /// The same starter, moved to the bottom of the depth chart, loses morale and says he wants a bigger role.
    func testBenchingAStarterLowersHisMorale() throws {
        var (game, club) = try offseason()
        let position = try XCTUnwrap([Position.lb, .cb, .wr, .dt].first { game.clubs[club].depth(at: $0).count >= 3 })
        let starter = try XCTUnwrap(game.clubs[club].depth(at: position).first { $0.weeksOut == 0 })
        let asStarter = game.moraleRole(of: starter, club: club, expectedRole: 0.9)
        game.clubs[club].move(starter.id, to: 10)
        let benched = game.moraleRole(of: starter, club: club, expectedRole: 0.9)
        XCTAssertGreaterThanOrEqual(asStarter, 0)
        XCTAssertLessThan(benched, -0.5)
        let feeling = PlayerMorale(role: benched, winning: 0, pay: 0, priorities: priorities(role: 0.9))
        XCTAssertEqual(feeling.reasons.first, "wants a bigger role")
        XCTAssertLessThan(feeling.level, PlayerMorale(role: asStarter, winning: 0, pay: 0, priorities: priorities(role: 0.9)).level)
        // A backup who has not earned more is not upset about it.
        XCTAssertGreaterThanOrEqual(game.moraleRole(of: starter, club: club, expectedRole: 0.1), 0)
    }

    func testWinningAndLosingClubsMoveMorale() throws {
        let (game, _) = try offseason(records: [4: (15, 2), 5: (2, 15)])
        XCTAssertGreaterThan(game.moraleWinning(club: 4), 0.4)
        XCTAssertLessThan(game.moraleWinning(club: 5), -0.4)
        let loser = PlayerMorale(role: 0, winning: game.moraleWinning(club: 5), pay: 0, priorities: priorities(winning: 0.9))
        XCTAssertEqual(loser.reasons.first, "frustrated by losing")
        // A player who cares more about winning minds losing more.
        let calm = PlayerMorale(role: 0, winning: game.moraleWinning(club: 5), pay: 0, priorities: priorities(winning: 0.1))
        XCTAssertLessThan(loser.score, calm.score)
    }

    func testAnUnderpaidVeteranMindsMoreThanAYoungPlayer() throws {
        var (game, club) = try offseason()
        let p = try XCTUnwrap(game.clubs[club].players.first { $0.position == .lb })
        game.market?.contracts[p.id] = try Deal(annual: 2_000, years: 2, guaranteed: 0, shape: .even)
        if game.playerHistory == nil { game.playerHistory = [:] }
        game.playerHistory?[p.id] = nil
        let young = game.moralePay(of: p, estimate: 10_000)
        let year = game.year
        game.playerHistory?[p.id] = (0..<6).reversed().map { PlayerSeason(year: year - $0, club: club, line: PlayerLine()) }
        let veteran = game.moralePay(of: p, estimate: 10_000)
        XCTAssertLessThan(veteran, -0.9)
        XCTAssertLessThan(veteran, young)
        XCTAssertLessThan(young, 0)
        XCTAssertGreaterThan(game.moralePay(of: p, estimate: 2_000), 0, "Paid in line feels a little good")
        let feeling = PlayerMorale(role: 0, winning: 0, pay: veteran, priorities: priorities(money: 0.9))
        XCTAssertEqual(feeling.reasons.first, "feels underpaid")
    }

    func testUnderpaymentUsesTheSameSeasonCountInActiveAndFiledHistory() throws {
        var (game, club) = try offseason()
        let player = try XCTUnwrap(game.clubs[club].players.first)
        game.market?.contracts[player.id] = try Deal(annual: 2_000, years: 2, guaranteed: 0, shape: .even)
        game.historyArchive = PlayerHistoryArchive(wrappedValue: nil)
        XCTAssertEqual(game.moralePay(of: player, estimate: 10_000), -0.3, accuracy: 0.000001)

        let seasons = (0..<4).reversed().map { PlayerSeason(year: game.year - $0, club: club, line: PlayerLine()) }
        for (count, expectedPay) in [(2, -0.3), (3, -0.7), (4, -1.0)] {
            let history = Array(seasons.suffix(count))
            var archive = game.historyArchive
            archive.filed[player.id] = nil
            archive.active = [player.id: history]
            game.historyArchive = archive
            let inline = game.moralePay(of: player, estimate: 10_000)
            XCTAssertEqual(inline, expectedPay, accuracy: 0.000001)

            archive.active?[player.id] = nil
            archive.filed[player.id] = try XCTUnwrap(FiledPlayerSeasons(history))
            game.historyArchive = archive
            XCTAssertEqual(game.moralePay(of: player, estimate: 10_000), inline)
            XCTAssertEqual(game.moralePay(of: player, estimate: 2_000), 0.1, accuracy: 0.000001)
        }
    }

    /// Morale counts only at his own club, and moves both the offer appeal and the re-sign lean.
    func testMoraleMovesTheResignLeanAndOnlyAtHisOwnClub() throws {
        let (game, club) = try offseason()
        let p = try XCTUnwrap(game.clubs[club].players.first { $0.position == .wr })
        XCTAssertNotNil(game.contractSituation(of: p, club: club, estimate: 5_000).morale)
        XCTAssertNil(game.contractSituation(of: p, club: (club + 1) % 32, estimate: 5_000).morale)

        let deal = try Deal(annual: 5_000, years: 3, guaranteed: 6_000, shape: .even)
        func valuation(_ morale: PlayerMorale) -> Valuation {
            var value = Valuation(estimate: 5_000, projectedGrade: 75, expectedRole: 0.8, fit: "", evidence: "")
            value.situation = ContractSituation(winning: 0.5, loyalty: 0.3, standing: 0.5, weight: 0.9, morale: morale)
            return value
        }
        let happy = valuation(PlayerMorale(role: 0.3, winning: 0.8, pay: 0.2, priorities: priorities()))
        let unhappy = valuation(PlayerMorale(role: -0.9, winning: -0.8, pay: -0.5, priorities: priorities()))
        XCTAssertEqual(happy.situation?.morale?.level, .happy)
        XCTAssertEqual(unhappy.situation?.morale?.level, .unhappy)
        XCTAssertGreaterThan(Evaluation.appeal(of: deal, to: p, club: game.clubs[club], value: happy),
                             Evaluation.appeal(of: deal, to: p, club: game.clubs[club], value: unhappy))
        let happyRead = Career.resignRead(player: p, value: happy, currentPay: 5_000)
        let unhappyRead = Career.resignRead(player: p, value: unhappy, currentPay: 5_000)
        XCTAssertGreaterThan(happyRead.lean, unhappyRead.lean)
        XCTAssertTrue(unhappyRead.reasons.contains { $0.hasPrefix("Morale: unhappy here") })
    }

    func testHoldoutChanceFollowsMoraleBeyondPay() {
        let underpaid = -1.0
        let happy = PlayerMorale(role: 0.3, winning: 0.9, pay: underpaid, priorities: priorities())
        let unhappy = PlayerMorale(role: -0.9, winning: -0.9, pay: underpaid, priorities: priorities())
        let neutral = PlayerMorale(role: 0, winning: 0, pay: underpaid, priorities: priorities())
        XCTAssertEqual(CampHoldout.moraleFactor(neutral), 1, accuracy: 0.001, "Pay alone does not change the old chance")
        XCTAssertEqual(CampHoldout.moraleFactor(nil), 1)
        XCTAssertLessThan(CampHoldout.moraleFactor(happy), 1)
        XCTAssertGreaterThan(CampHoldout.moraleFactor(unhappy), 1)
        XCTAssertGreaterThanOrEqual(CampHoldout.moraleFactor(happy), 0.4)
        XCTAssertLessThanOrEqual(CampHoldout.moraleFactor(unhappy), 1.8)
    }
}
