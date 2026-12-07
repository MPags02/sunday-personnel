import XCTest
@testable import PersonnelCore

/// Rivals that are losing, rebuilding or out of cap room list veterans and take picks for them (#367). A buyer can send
/// back the starter a veteran replaces, and rivals listen on quarterbacks they no longer start (#368).
final class RivalSellerDeskTests: XCTestCase {
    func testLosingRivalsSellInSeasonAndTheGMNeverDoes() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        while career.week < 6 { try career.advanceWeek() }
        XCTAssertEqual(career.market?.phase, .season)
        XCTAssertNil(career.rivalSaleReason(for: user))
        for id in career.clubs.indices where id != user {
            let record = career.regularSeasonRecord(of: id)
            XCTAssertGreaterThanOrEqual(record.games, 4)
            let losing = record.wins * 5 <= record.games * 2
            XCTAssertEqual(career.rivalSaleReason(for: id), losing ? .outOfContention : nil)
            guard losing else { continue }
            let listed = career.rivalSaleCandidates(for: id, reason: .outOfContention)
            let market = try XCTUnwrap(career.market)
            for player in listed {
                let deal = try XCTUnwrap(market.contracts[player.id])
                XCTAssertTrue(player.age >= 29 || (deal.years == 1 && player.age >= 26), "Only veterans and expiring deals are listed.")
                XCTAssertEqual(player.weeksOut, 0)
            }
        }
    }

    func testShortSeasonControlsSellerRecordAndRentalWeeks() throws {
        var career = Career(seed: 918, rules: LeagueRules(regularSeasonGames: 8))
        let user = career.openings[0]
        try career.acceptJob(user)
        let seller = try XCTUnwrap(career.clubs.indices.first { $0 != user })
        let player = try XCTUnwrap(career.clubs[seller].players.first)
        career.market?.contracts[player.id] = try Deal(annual: 8_000, years: 1, guaranteed: 0, shape: .even)
        career.market?.extensions[player.id] = nil
        career.market?.phase = .season
        career.schedule = [
            Fixture(id: 1, week: 8, home: seller, away: user, homeScore: 21, awayScore: 14),
            Fixture(id: 2, week: 9, home: seller, away: user, homeScore: 14, awayScore: 21)
        ]

        let record = career.regularSeasonRecord(of: seller)
        XCTAssertEqual(record.wins, 1)
        XCTAssertEqual(record.games, 1)
        XCTAssertEqual(career.tradePartnerLines().first { $0.club == seller }?.record, "1–0")

        career.week = 5
        XCTAssertEqual(career.rentalShare([player.id]), 0.5)
    }

    func testASellerAsksLessOnlyForAListedVeteran() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        while career.week < 6 { try career.advanceWeek() }
        let seller = try XCTUnwrap(career.clubs.indices.first { id in
            career.rivalSaleReason(for: id) != nil && !career.rivalSaleCandidates(for: id, reason: .outOfContention).isEmpty
        })
        let listed = Set(career.rivalSaleCandidates(for: seller, reason: .outOfContention).map(\.id))
        let veteran = try XCTUnwrap(career.clubs[seller].players.first { listed.contains($0.id) })
        let buyer = try XCTUnwrap(career.clubs.indices.first { $0 != seller && $0 != user })
        let pick = try XCTUnwrap(career.availablePicks(buyer).first)
        let sale = TradeProposal(id: 1, buyer: buyer, seller: seller, offered: TradeAssets(picks: [pick.id]),
                                 wanted: TradeAssets(players: [veteran.id]), year: career.year, week: career.week)
        XCTAssertEqual(career.saleAskingShare(sale), RivalSaleReason.outOfContention.askingShare * career.rentalShare([veteran.id]), accuracy: 1e-9)
        XCTAssertLessThan(career.saleAskingShare(sale), 1)

        if let kept = career.clubs[seller].players.first(where: { !listed.contains($0.id) }) {
            var other = sale
            other.wanted = TradeAssets(players: [kept.id])
            XCTAssertEqual(career.saleAskingShare(other), 1)
            other.wanted = TradeAssets(players: [veteran.id, kept.id])
            XCTAssertEqual(career.saleAskingShare(other), 1, "Every player in the package must be listed for a discount.")
        }
        var withPick = sale
        withPick.wanted.picks = [try XCTUnwrap(career.availablePicks(seller).first).id]
        XCTAssertEqual(career.saleAskingShare(withPick), 1, "A package that also asks for a pick pays full price.")
    }

    func testRebuildingRivalsListInTheOffseasonAndTheDeskDrawsNoRandomNumbers() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        let market = try XCTUnwrap(career.market)
        XCTAssertEqual(market.phase, .freeAgency)
        for id in career.clubs.indices where id != user {
            let short = career.signingRoom(market, club: career.clubs[id], signing: .k) < 0
            let expected: RivalSaleReason? = short ? .capRelief : career.offices[id].targetWins <= 7 ? .rebuilding : nil
            XCTAssertEqual(career.rivalSaleReason(for: id), expected)
        }
        let before = career.random
        career.runSellerDesk()
        XCTAssertEqual(career.random, before)
        for club in career.clubs { XCTAssertLessThanOrEqual(club.players.count, 90) }
        let ledger = try XCTUnwrap(career.market)
        for club in career.clubs { XCTAssertGreaterThanOrEqual(ledger.capRoom(for: club), 0) }
    }

    func testSurplusQuarterbacksAndReturnedStartersFollowOwnRatings() throws {
        var career = Career(seed: 918)
        let user = career.openings[0]
        try career.acceptJob(user)
        while career.week < 6 { try career.advanceWeek() }
        let market = try XCTUnwrap(career.market)
        XCTAssertTrue(career.rivalSurplusQuarterbacks(for: user).isEmpty, "The GM's club never lists a player on its own.")
        var surplus = 0
        for id in career.clubs.indices where id != user {
            let healthy = career.clubs[id].depth(at: .qb).filter { $0.weeksOut == 0 }
            let listed = career.rivalSurplusQuarterbacks(for: id)
            surplus += listed.count
            if !listed.isEmpty { XCTAssertGreaterThan(healthy.count, Position.qb.minimumRosterDepth) }
            for player in listed {
                XCTAssertNotEqual(player.id, healthy.first?.id, "A club never lists the quarterback it starts.")
                XCTAssertGreaterThanOrEqual(player.grade, 66)
                XCTAssertGreaterThan(market.contracts[player.id]?.years ?? 0, 0)
            }
            for position in [Position.qb, .wr, .cb, .edge] {
                guard let back = career.saleReturnPlayer(for: id, at: position) else { continue }
                let club = career.clubs[id]
                let starters = club.depth(at: position).filter { $0.weeksOut == 0 }.prefix(position.startingJobs(in: club.plan))
                XCTAssertTrue(starters.contains { $0.id == back.id }, "Only a starter goes back.")
                let eligible = starters.filter { (market.contracts[$0.id]?.years ?? 0) > 0 && market.contracts[$0.id]?.developmentalPay == nil }
                XCTAssertEqual(back.grade, eligible.map(\.grade).min(), "The buyer sends back its weakest starter by its own exact ratings.")
            }
        }
        XCTAssertGreaterThan(surplus, 0, "Some rival plays a starting-grade quarterback behind its starter.")
    }
}
