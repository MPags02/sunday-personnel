import XCTest
@testable import PersonnelCore

final class CompetingStarterOfferTests: XCTestCase {
    func testACommittedSecondStarterCanMakeOneGuaranteedSeasonWorthOffering() throws {
        var spring = Career(seed: 6026)
        try spring.acceptJob(spring.openings[0])
        let id = try XCTUnwrap(spring.clubs.first { $0.id != spring.userClub }?.id)
        var market = try XCTUnwrap(spring.market)
        market.phase = .freeAgency
        market.round = 1
        market.contracts = [:]
        market.dead[id] = []
        spring.draft = nil
        spring.clubs[id].players.removeAll { $0.position == .qb || $0.position == .wr }
        let club = spring.clubs[id]
        func player(_ position: Position, skills: Double) throws -> Athlete {
            var p = try XCTUnwrap(market.freeAgents.first { $0.position == position })
            p.skills = Skills(power: skills, speed: skills, technique: skills, awareness: skills, hands: skills, stamina: skills)
            p.age = 27
            p.weeksOut = 0
            return p
        }
        let qb = try player(.qb, skills: 87), receiver = try player(.wr, skills: 84)
        var other = try XCTUnwrap(market.freeAgents.first { $0.position == .qb && $0.id != qb.id })
        other.skills = Skills(power: 72, speed: 72, technique: 72, awareness: 72, hands: 72, stamina: 72)
        other.age = 34
        let pool = [qb.id: qb, receiver.id: receiver, other.id: other]
        market.freeAgents = [qb, receiver, other]
        spring.market = market
        let q = spring.evaluation(of: qb, for: id), w = spring.evaluation(of: receiver, for: id)
        XCTAssertGreaterThanOrEqual(q.expectedRole, 0.8)
        XCTAssertGreaterThanOrEqual(w.expectedRole, 0.8)
        let salary = q.estimate * 6 / 5
        let original = try Deal(annual: salary, years: 1, guaranteed: salary / 3, shape: .even)
        let wrSalary = max(w.estimate, salary)
        let wrTerms = try Deal(annual: wrSalary, years: 2, guaranteed: wrSalary, shape: .even)
        let guaranteed = try XCTUnwrap(Evaluation.leastExpensiveTerms(upTo: salary, terms: {
            try! Deal(annual: $0, years: 1, guaranteed: $0, shape: .even)
        }, accepted: {
            $0.guaranteed >= original.guaranteed && Evaluation.appeal(of: $0, to: qb, club: club, value: q) >= market.acceptanceTarget(for: q)
        }))
        XCTAssertGreaterThan(salary - guaranteed.current, 2_000)
        var booked = market, signedClub = club
        booked.contracts[qb.id] = guaranteed
        signedClub.players.append(qb)
        let receiverRoom = spring.signingRoom(booked, club: signedClub, signing: .wr)
        let debt = receiverRoom - wrTerms.current - 1_000
        market.dead[id] = [debt]
        XCTAssertGreaterThanOrEqual(spring.signingRoom(market, club: club, signing: .qb), original.current)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: wrTerms, to: receiver, club: club, value: w), market.acceptanceTarget(for: w))
        let qbBid = MarketOffer(playerID: qb.id, clubID: id, deal: original)
        let wrBid = MarketOffer(playerID: receiver.id, clubID: id, deal: wrTerms)
        let qbSearch = RivalMarketSearch(club: id, position: .qb, candidates: [qbBid], openings: 1)
        let wrSearch = RivalMarketSearch(club: id, position: .wr, candidates: [wrBid], openings: 1)
        let inquiry = [qb.id: [qbBid]]
        func plan(_ jobs: [RivalMarketSearch], _ m: LeagueMarket) -> RivalMarketPlan {
            spring.fundCompetingStarters(in: RivalMarketPlan(searches: jobs, inquiries: inquiry), pool: pool, market: m)
        }
        let revised = plan([qbSearch, wrSearch], market)
        XCTAssertEqual(revised.searches[0].candidates[0].deal, guaranteed)
        XCTAssertEqual(revised.inquiries[qb.id]?.first?.deal, guaranteed)
        XCTAssertEqual(revised.searches[1].candidates[0].deal, wrTerms)
        XCTAssertEqual(plan([qbSearch], market).searches[0].candidates[0].deal, original)
        XCTAssertEqual(plan([qbSearch, wrSearch], booked).searches[0].candidates[0].deal, original)
        var ampleRoom = market
        ampleRoom.dead[id] = []
        XCTAssertEqual(plan([qbSearch, wrSearch], ampleRoom).searches[0].candidates[0].deal, original)
        var noRoom = market
        noRoom.dead[id] = [debt + 3_000]
        XCTAssertEqual(plan([qbSearch, wrSearch], noRoom).searches[0].candidates[0].deal, original)
        var futureDebt = market
        futureDebt.dead[id] = [debt, market.cap]
        XCTAssertEqual(plan([qbSearch, wrSearch], futureDebt).searches[0].candidates[0].deal, original)
        var secure = qbBid
        secure.deal = try Deal(annual: salary, years: 1, guaranteed: salary, shape: .even)
        let secureSearch = RivalMarketSearch(club: id, position: .qb, candidates: [secure], openings: 1)
        XCTAssertEqual(plan([secureSearch, wrSearch], market).searches[0].candidates[0].deal, secure.deal)
        var minimum = wrBid
        minimum.deal = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let poorBid = RivalMarketSearch(club: id, position: .wr, candidates: [minimum], openings: 1)
        XCTAssertEqual(plan([qbSearch, poorBid], market).searches[0].candidates[0].deal, original)

        // The other quarterback keeps his actual multi-year terms. Both are still available as fallbacks.
        let veteran = MarketOffer(playerID: other.id, clubID: id,
                                 deal: try Deal(annual: q.estimate, years: 2, guaranteed: q.estimate, shape: .even))
        let twoQBs = RivalMarketSearch(club: id, position: .qb, candidates: [veteran, qbBid], openings: 1)
        let ranked = plan([twoQBs, wrSearch], market).searches[0].candidates
        XCTAssertEqual(ranked.map(\.playerID), [qb.id, other.id])
        XCTAssertEqual(ranked.map(\.deal), [guaranteed, veteran.deal])
    }
}
