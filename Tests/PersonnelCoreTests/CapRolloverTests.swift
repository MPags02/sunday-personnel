import XCTest
@testable import PersonnelCore

final class CapRolloverTests: XCTestCase {
    func testRetentionCarriesTheClosedLedgerIncludingSalaryAndDeadMoney() throws {
        var career = Career(seed: 918)
        try career.acceptJob(career.openings[0])
        while !career.seasonEnded { try career.advanceWeek() }
        while career.market?.reserves?.waivers.isEmpty == false { career.settleWaivers() }

        var market = try XCTUnwrap(career.market)
        let under = try XCTUnwrap(career.clubs.first { market.capRoom(for: $0) >= 17_000 })
        let atCap = try XCTUnwrap(career.clubs.first { $0.id != under.id && market.capRoom(for: $0) >= 0 })
        let roomBeforeExtraPay = market.capRoom(for: under)
        let practicePay = 1_200
        let activePay = 3_100
        market.developmentalPayEarned = market.developmentalPayEarned ?? [:]
        market.developmentalPayEarned?[under.id, default: 0] += practicePay
        market.activePayroll?.earnedByClub[under.id, default: [:]][800_001] = activePay

        let carry = 10_000
        let earlierDead = market.dead[under.id]?.first ?? 0
        market.dead[under.id] = [earlierDead + roomBeforeExtraPay - practicePay - activePay - carry, 750]
        let otherDead = market.dead[atCap.id]?.first ?? 0
        market.dead[atCap.id] = [otherDead + market.capRoom(for: atCap)]
        XCTAssertEqual(market.capRoom(for: under), carry)
        XCTAssertEqual(market.capRoom(for: atCap), 0)
        let closingYear = career.year
        career.market = market

        try career.openRetention()
        let opened = try XCTUnwrap(career.market)
        XCTAssertEqual(opened.cap, market.cap)
        XCTAssertEqual(opened.capRollover?.fromYear, closingYear)
        XCTAssertEqual(opened.capRollover?.amount(for: under.id), carry)
        XCTAssertEqual(opened.capRollover?.amount(for: atCap.id), 0)
        XCTAssertEqual(opened.dead[under.id]?.first, 750)
        XCTAssertEqual(opened.adjustedCap(for: under.id), market.cap + carry)
        XCTAssertEqual(opened.adjustedCap(for: under.id, year: 1), market.cap)
        XCTAssertEqual(career.personnelYear, closingYear + 1)
        XCTAssertThrowsError(try career.openRetention())
        let restored = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        XCTAssertEqual(restored.market?.capRollover, opened.capRollover)
    }

    func testOlderSaveHasNoCarryAndOnlyUnspentRoomRollsAgain() throws {
        let career = Career(seed: 918)
        let club = try XCTUnwrap(career.clubs.first)
        let clean = try XCTUnwrap(career.market)
        var market = try PropertyListDecoder().decode(LeagueMarket.self, from: PropertyListEncoder().encode(clean))
        XCTAssertNil(market.capRollover)
        XCTAssertEqual(market.adjustedCap(for: club.id), clean.cap)

        market.dead[club.id] = [clean.cap - clean.committed(club) - 10_000]
        market.closeCapYear(2026, clubs: [club])
        XCTAssertEqual(market.capRollover?.amount(for: club.id), 10_000)
        market.dead[club.id] = [clean.cap - clean.committed(club) + 4_000]
        market.closeCapYear(2026, clubs: [club])
        XCTAssertEqual(market.capRollover?.amount(for: club.id), 10_000)
        market.closeCapYear(2027, clubs: [club])
        XCTAssertEqual(market.capRollover?.amount(for: club.id), 6_000)
    }

    func testOfferCanUseCarryThisYearAndStillNeedsFutureFunding() throws {
        var game = Career(seed: 918)
        let original = try XCTUnwrap(game.market)
        let player = try XCTUnwrap(original.freeAgents.first { $0.age >= 27 })
        // A club whose second season can fund the offer, so only this year's room decides whether it fits.
        var found: (club: GameClub, offer: Deal, before: ContractOutlook)?
        for club in game.clubs where found == nil {
            let unadjusted = game.signingRoom(original, club: club, signing: player.position)
            let offer = try Deal(annual: unadjusted + 1_000, years: 2, guaranteed: 0, shape: .even)
            let outlook = try game.contractOutlook(for: player, club: club.id, deal: offer, extending: false)
            if outlook.seasons[1].room >= 0 { found = (club, offer, outlook) }
        }
        let (club, offer, before) = try XCTUnwrap(found)
        XCTAssertEqual(before.seasons[0].room, -1_000)
        XCTAssertFalse(before.fitsCap)

        var rolled = original
        rolled.dead[club.id] = [original.capRoom(for: club) - 10_000]
        rolled.closeCapYear(game.year - 1, clubs: [club])
        rolled.dead = original.dead
        game.market = rolled
        let after = try game.contractOutlook(for: player, club: club.id, deal: offer, extending: false)
        XCTAssertEqual(after.seasons[0].room, 9_000)
        XCTAssertEqual(after.seasons[1].room, before.seasons[1].room)
        XCTAssertTrue(after.fitsCap)
    }
}
