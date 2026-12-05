import XCTest
@testable import PersonnelCore

final class ContractRestructureTests: XCTestCase {
    private func careerWithVeteran() throws -> (Career, Int, Athlete) {
        var career = Career(seed: 918)
        let club = career.openings[0]
        try career.acceptJob(club)
        let player = try XCTUnwrap(career.clubs[club].players.first)
        var legacy = try Deal(annual: 12_000, years: 3, guaranteed: 4_000, shape: .even)
        legacy.proration = nil
        career.market?.contracts[player.id] = legacy
        return (career, club, player)
    }

    func testConversionPreservesCashAndTotalCapAndSurvivesSaving() throws {
        var (career, club, player) = try careerWithVeteran()
        let before = try XCTUnwrap(career.market)
        let team = career.clubs[club]
        let amount = 9_001
        let quote = try career.restructureQuote(for: player.id, amount: amount)
        XCTAssertTrue(quote.accepted)
        XCTAssertTrue(quote.fitsCap)
        XCTAssertEqual(quote.roomCreated, 6_000)
        XCTAssertEqual(quote.newGuarantee, 5_001)
        XCTAssertEqual(quote.seasons.map(\.capCharge), [6_000, 15_000, 15_000])
        XCTAssertEqual(quote.seasons.map(\.deadIfReleased), [9_001, 6_000, 3_000])
        try career.restructure(player.id, amount: amount)
        let after = try XCTUnwrap(career.market)
        XCTAssertEqual(after.contracts[player.id]?.salaries.reduce(0, +), 36_000 - amount)
        for (year, delta) in [-6_000, 3_000, 3_000].enumerated() {
            XCTAssertEqual(after.committed(team, year: year) - before.committed(team, year: year), delta)
        }
        let restored = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        XCTAssertEqual(restored.market?.bonusProration, after.bonusProration)
        XCTAssertEqual(restored.market?.contracts[player.id], after.contracts[player.id])
    }

    func testMidseasonConversionRetainsPaidSalaryAndCarriesUnspentRoom() throws {
        var (career, club, player) = try careerWithVeteran()
        let team = career.clubs[club]
        career.week = 9
        career.market?.recordActiveWeek(8, clubs: career.clubs)
        var control = try XCTUnwrap(career.market)
        control.recordActiveWeek(18, clubs: career.clubs)
        let controlRoom = control.capRoom(for: team)
        control.closeCapYear(career.year, clubs: [team])
        let originalCarry = try XCTUnwrap(control.capRollover?.amount(for: club))

        let amount = 4_002
        let quote = try career.restructureQuote(for: player.id, amount: amount)
        try career.restructure(player.id, amount: amount)
        career.market?.recordActiveWeek(9, clubs: career.clubs)
        XCTAssertEqual(career.market?.activePayroll?.earnedByClub[club]?[player.id], 5_599)
        career.market?.recordActiveWeek(18, clubs: career.clubs)
        XCTAssertEqual(career.market?.activePayroll?.earnedByClub[club]?[player.id], 12_000 - amount)
        XCTAssertEqual(career.market?.contracts[player.id]?.current, 0)
        XCTAssertEqual(career.market?.contracts[player.id]?.tagCapNumber, 12_000 - amount)
        XCTAssertEqual(career.market?.remainingBonus(for: player.id), amount)

        var closing = try XCTUnwrap(career.market)
        XCTAssertEqual(closing.capRoom(for: team), controlRoom + quote.roomCreated)
        closing.closeCapYear(career.year, clubs: [team])
        let newCarry = try XCTUnwrap(closing.capRollover?.amount(for: club))
        XCTAssertGreaterThan(newCarry, originalCarry)
        XCTAssertEqual(newCarry, max(0, controlRoom + quote.roomCreated))
        closing.advanceBonusYear()
        XCTAssertEqual(closing.scheduledBonus(for: player.id), 1_334)
        XCTAssertEqual(closing.remainingBonus(for: player.id), 2_668)
    }

    func testConversionUsesAllRemainingSalaryWeeksInShortSeason() throws {
        var career = Career(seed: 918, rules: LeagueRules(regularSeasonGames: 8))
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let player = try XCTUnwrap(career.clubs[club].players.first).id
        let clubs = career.clubs
        let seasonWeeks = career.regularSeasonWeeks
        var deal = try Deal(annual: 18_000, years: 3, guaranteed: 4_000, shape: .even)
        deal.proration = nil
        career.market?.contracts[player] = deal
        career.market?.recordActiveWeek(4, clubs: clubs, regularSeasonWeeks: seasonWeeks)
        career.week = 5

        XCTAssertEqual(career.market?.contracts[player]?.current, 9_000)
        let quote = try career.restructureQuote(for: player, amount: 6_000)
        XCTAssertEqual(quote.roomCreated, 4_000)
        try career.restructure(player, amount: 6_000)

        var restored = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        restored.market?.recordActiveWeek(5, clubs: clubs, regularSeasonWeeks: seasonWeeks)
        XCTAssertEqual(restored.market?.activePayroll?.earnedByClub[club]?[player], 9_750)
        restored.week = 8
        XCTAssertGreaterThan(restored.contractRestructureLimit(player), 0)
        restored.week = restored.firstPlayoffWeek
        XCTAssertEqual(restored.contractRestructureLimit(player), 0)
        restored.market?.recordActiveWeek(8, clubs: clubs, regularSeasonWeeks: seasonWeeks)
        XCTAssertEqual(restored.market?.activePayroll?.earnedByClub[club]?[player], 12_000)
        XCTAssertEqual(restored.market?.contracts[player]?.current, 0)
        XCTAssertEqual(restored.market?.remainingBonus(for: player), 6_000)
    }

    func testTradeAndReleaseAccelerateOnlyThePayingClubsRemainingBonus() throws {
        var (career, club, player) = try careerWithVeteran()
        try career.restructure(player.id, amount: 6_000)
        let copy = career
        let other = (club + 1) % career.clubs.count
        let priorDead = career.market?.dead[club]?.first ?? 0
        let trade = TradeProposal(id: 1, buyer: other, seller: club, offered: TradeAssets(),
                                  wanted: TradeAssets(players: [player.id]), year: career.year, week: career.week)
        career.transferAssets(trade)
        XCTAssertEqual(career.market?.remainingBonus(for: player.id), 0)
        XCTAssertEqual(career.market?.dead[club]?.first, priorDead + 6_000)
        XCTAssertEqual(career.market?.dead[other], copy.market?.dead[other])
        XCTAssertEqual(career.market?.contracts[player.id]?.current, 6_000)

        var releasing = copy
        releasing.market?.advanceBonusYear()
        releasing.market?.contracts[player.id]?.payYear()
        XCTAssertEqual(releasing.market?.remainingBonus(for: player.id), 4_000)
        try releasing.release(player.id)
        XCTAssertEqual(releasing.market?.remainingBonus(for: player.id), 0)
        XCTAssertEqual(releasing.market?.dead[club]?.first, priorDead + 4_000)
    }

    func testConvertingSalaryKeepsExistingSigningBonusesAndQuotesTheirReleaseCharges() throws {
        var (career, club, player) = try careerWithVeteran()
        let team = career.clubs[club]
        let deal = try Deal(annual: 12_000, years: 3, guaranteed: 4_000, shape: .even)
        let agreed = try Deal(annual: 9_000, years: 2, guaranteed: 3_000, shape: .even)
        career.market?.contracts[player.id] = deal
        career.market?.extensions[player.id] = agreed
        let limit = career.contractRestructureLimit(player.id)
        XCTAssertEqual(limit, deal.current - 800 - LeagueMarket.minimumSalary)
        XCTAssertThrowsError(try career.restructureQuote(for: player.id, amount: limit + 1))

        let quote = try career.restructureQuote(for: player.id, amount: 9_001)
        XCTAssertEqual(quote.roomCreated, 6_000)
        XCTAssertEqual(quote.newGuarantee, 7_401)
        XCTAssertEqual(quote.seasons.map(\.capCharge), [6_000, 15_000, 15_000, 9_000, 9_000])
        XCTAssertEqual(quote.seasons.map(\.deadIfReleased), [14_401, 10_600, 6_800, 3_000, 900])
        try career.restructure(player.id, amount: 9_001)
        let ledger = try XCTUnwrap(career.market)
        XCTAssertEqual(ledger.contracts[player.id]?.proration, deal.proration)
        XCTAssertEqual(ledger.contracts[player.id]?.guaranteed, 2_400)
        XCTAssertEqual(ledger.releaseSavings(for: player.id), -7_201)
        XCTAssertTrue(ledger.releaseImpact(player.id)?.contains("Bonus charged on release · $13,201,000") == true)

        let mutatingCharges = ledger.releaseCharges(for: player.id)
        XCTAssertEqual(mutatingCharges, [4_200, 0, 0, 1_200, 0])
        var withoutPlayer = team
        withoutPlayer.players.removeAll { $0.id == player.id }
        let opening = SigningOpening(club: withoutPlayer, releaseCharges: mutatingCharges, released: player)
        var filing = ledger
        filing.recordRelease(player, from: team)
        var camp = career
        camp.market?.phase = .camp
        let projection = try camp.campProjection(for: club)
        let cutdownRow = try XCTUnwrap(projection.players.first { $0.id == player.id })
        XCTAssertEqual(cutdownRow.releaseCharge, (filing.dead[club]?.first ?? 0) - (ledger.dead[club]?.first ?? 0))
        XCTAssertEqual(cutdownRow.releaseCharge, 13_201)
        XCTAssertEqual((filing.dead[club]?.reduce(0, +) ?? 0) - (ledger.dead[club]?.reduce(0, +) ?? 0),
                       quote.seasons.first?.deadIfReleased)
        for year in 0..<quote.seasons.count {
            XCTAssertEqual(filing.capRoom(for: withoutPlayer, year: year),
                           ledger.capRoom(for: withoutPlayer, year: year) - opening.capExpense(in: ledger, year: year))
        }
    }

    func testRejectsFutureCapShortfallWithoutMutatingTheCareer() throws {
        var (career, club, player) = try careerWithVeteran()
        let team = career.clubs[club]
        let market = try XCTUnwrap(career.market)
        let currentDead = market.dead[club]?.first ?? 0
        let futureDead = market.dead[club]?.dropFirst().first ?? 0
        career.market?.dead[club] = [currentDead, futureDead + market.capRoom(for: team, year: 1)]
        let before = career
        XCTAssertFalse(try career.restructureQuote(for: player.id, amount: 6_000).fitsCap)
        XCTAssertThrowsError(try career.restructure(player.id, amount: 6_000)) {
            XCTAssertEqual($0 as? DealError, .overCap)
        }
        XCTAssertEqual(career, before)
    }
}
