import XCTest
@testable import PersonnelCore

/// #308: a rival that cut a player at camp or in season does not bid for him again that season at market pay.
final class ReleasedPlayerReturnTests: XCTestCase {
    func testARivalDoesNotBidAgainForAVeteranItCutThisSeason() throws {
        var start = Career(seed: 6184)
        let user = start.openings[0]
        try start.acceptJob(user)
        start.week = 3
        start.market?.newsWeek = 3
        // The example is a cut veteran whom his old club would still bid for if it had no record of the release.
        let candidates = (1...8).flatMap { offset -> [(rival: Int, veteran: Athlete)] in
            let rival = (user + offset) % start.clubs.count
            return start.clubs[rival].players.filter { $0.age >= 26 }.sorted { a, b in
                let left = start.market?.contracts[a.id]?.originalAnnual ?? 0, right = start.market?.contracts[b.id]?.originalAnnual ?? 0
                return left == right ? a.id < b.id : left > right
            }.prefix(10).map { (rival, $0) }
        }
        for (rival, veteran) in candidates {
            var game = start
            try game.release(veteran.id, from: rival)
            XCTAssertEqual(game.market?.activeReleasesSinceSpring(clubs: game.clubs)[veteran.id], rival)
            game.week = 5
            game.market?.newsWeek = 5
            // The GM's call puts the veteran on every club's list, not only those short at his position.
            game.market?.offers.append(MarketOffer(playerID: veteran.id, clubID: user,
                                                   deal: try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)))
            let ledger = try XCTUnwrap(game.market)
            var forgetful = ledger
            forgetful.transactionSeasons?[ledger.newsYear ?? game.year]?.removeAll {
                $0.playerIDs == [veteran.id] && $0.summary.hasSuffix(" released \(veteran.name).")
            }
            XCTAssertNil(forgetful.activeReleasesSinceSpring(clubs: game.clubs)[veteran.id])
            func rivalOffers(_ m: LeagueMarket) throws -> [MarketOffer] {
                var copy = game
                copy.market = m
                let plan = try copy.rivalMarketPlan(in: m, priority: LeagueMarket.neutralListing(m.freeAgents), user: user, limit: 53)
                return plan.searches.filter { $0.club == rival }.flatMap(\.candidates).filter { $0.playerID == veteran.id }
            }
            guard try rivalOffers(forgetful).contains(where: { $0.deal.originalAnnual > LeagueMarket.minimumSalary }) else { continue }
            let healthy = game.clubs[rival].depth(at: veteran.position).filter { $0.weeksOut == 0 }.count
            let offers = try rivalOffers(ledger)
            if healthy >= veteran.position.startingJobs(in: game.clubs[rival].plan) {
                XCTAssertTrue(offers.isEmpty, "a club with healthy starters does not call the player it cut")
            }
            for offer in offers {
                XCTAssertEqual(offer.deal.originalAnnual, LeagueMarket.minimumSalary)
                XCTAssertEqual(offer.deal.years, 1)
                XCTAssertEqual(offer.deal.guaranteed, 0)
            }
            // Next spring the release no longer counts against him.
            game.market?.phase = .freeAgency
            XCTAssertTrue(game.market?.activeReleasesSinceSpring(clubs: game.clubs).isEmpty == true)
            return
        }
        XCTFail("no cut veteran drew a bid from his old club without the release record")
    }

    func testACutVeteranCanReturnOnlyAtTheMinimumWhenInjuriesEmptyHisStartingJob() throws {
        var game = Career(seed: 6184)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.week = 3
        game.market?.newsWeek = 3
        let rival = (user + 1) % game.clubs.count
        let veteran = try XCTUnwrap(game.clubs[rival].players.filter { $0.age >= 26 && $0.position != .qb }.max { a, b in
            let left = game.market?.contracts[a.id]?.originalAnnual ?? 0, right = game.market?.contracts[b.id]?.originalAnnual ?? 0
            return left == right ? a.id > b.id : left < right
        })
        try game.release(veteran.id, from: rival)
        // Every remaining player at his position is hurt, so the club has an empty starting job.
        for i in game.clubs[rival].players.indices where game.clubs[rival].players[i].position == veteran.position {
            game.clubs[rival].players[i].weeksOut = 4
        }
        game.week = 5
        game.market?.newsWeek = 5
        let ledger = try XCTUnwrap(game.market)
        let plan = try game.rivalMarketPlan(in: ledger, priority: LeagueMarket.neutralListing(ledger.freeAgents), user: user, limit: 53)
        for offer in plan.searches.filter({ $0.club == rival }).flatMap(\.candidates) where offer.playerID == veteran.id {
            XCTAssertEqual(offer.deal.originalAnnual, LeagueMarket.minimumSalary)
            XCTAssertEqual(offer.deal.years, 1)
            XCTAssertEqual(offer.deal.guaranteed, 0)
        }
    }
}
