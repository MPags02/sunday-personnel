import XCTest
@testable import PersonnelCore

/// A rival's spring bid prices the workload its own coach would give the player, not roster order.
final class SpringCoachWorkloadTests: XCTestCase {
    private func contestedCenter(seed: UInt64 = 41827) throws
        -> (game: Career, user: Int, buyer: Int, first: Athlete, second: Athlete, candidate: Athlete) {
        var game = Career(seed: seed)
        let user = game.openings[0]
        try game.acceptJob(user)
        let buyer = (user + 1) % game.clubs.count
        let style = try XCTUnwrap(game.clubs[buyer].depth(at: .c).first).style
        func center(_ id: Int, _ name: String, _ skill: Double) -> Athlete {
            Athlete(id: id, name: name, position: .c, age: 28,
                    skills: Skills(power: skill, speed: skill, technique: skill, awareness: skill,
                                   hands: skill, stamina: skill), style: style)
        }
        // Roster order lists the weak starter first. The club's staff read favors the returning reserve.
        let first = center(900_001, "Current starter", 43)
        let second = center(900_002, "Returning reserve", 94)
        let candidate = center(900_003, "Incoming center", 72)
        game.clubs[buyer].players.removeAll { $0.position == .c }
        game.clubs[buyer].players += [first, second]
        game.market?.phase = .freeAgency
        game.market?.round = 1
        game.market?.freeAgents.append(candidate)
        return (game, user, buyer, first, second, candidate)
    }

    func testRivalPricesTheWorkloadItsCoachLeavesBehindAPreferredIncumbent() throws {
        var (game, _, buyer, first, second, candidate) = try contestedCenter()
        let price = game.evaluation(of: candidate, for: buyer)
        XCTAssertEqual(price.job, "Starter workload")
        let bid = game.springBidValuation(of: candidate, for: buyer)
        XCTAssertEqual(bid.coachPrefers, second.name)
        XCTAssertLessThan(bid.expectedRole, 0.60)
        XCTAssertLessThan(bid.estimate, price.estimate)
        XCTAssertEqual(bid.projectedGrade, price.projectedGrade)
        XCTAssertEqual(bid.estimate, game.evaluation(of: candidate, for: buyer, workload: bid.expectedRole).estimate)
        let coach = try XCTUnwrap(game.prepareSpringCoachDepth(for: buyer))
        XCTAssertEqual(game.springBidValuation(of: candidate, for: buyer, coachDepth: coach, freeAgentIDs: [candidate.id]), bid)
        XCTAssertEqual(game.springBidValuation(of: candidate, for: buyer, coachDepth: coach, freeAgentIDs: []), price)

        // The GM's board keeps its estimate and only names the competition. The depth chart is unchanged.
        let card = game.scoutedContractValue(of: candidate, for: buyer)
        XCTAssertEqual(card.estimate, price.estimate)
        XCTAssertEqual(card.coachPrefers, second.name)
        XCTAssertEqual(game.clubs[buyer].depth(at: .c).map(\.id), [first.id, second.id])

        // An incumbent who will miss the season leaves the starting job to the free agent.
        let index = try XCTUnwrap(game.clubs[buyer].players.firstIndex { $0.id == second.id })
        game.clubs[buyer].players[index].weeksOut = 50
        let open = game.springBidValuation(of: candidate, for: buyer)
        XCTAssertNil(open.coachPrefers)
        XCTAssertEqual(open.expectedRole, game.evaluation(of: candidate, for: buyer).expectedRole)
        XCTAssertEqual(open.estimate, game.evaluation(of: candidate, for: buyer).estimate)
        let hurt = try XCTUnwrap(game.prepareSpringCoachDepth(for: buyer))
        XCTAssertEqual(game.springBidValuation(of: candidate, for: buyer, coachDepth: hurt, freeAgentIDs: [candidate.id]), open)
    }

    func testPreparedDepthKeepsTheIncumbentWhenTheSpringCandidateTies() throws {
        var (game, _, buyer, _, incumbent, candidate) = try contestedCenter()
        candidate.skills = incumbent.skills
        game.market?.freeAgents = [candidate]
        game.market?.lastRosterSeason = FiledRosterSeason(year: game.year, complete: true,
                                                            playersByClub: [buyer: [incumbent.id, candidate.id]])
        let coach = try XCTUnwrap(game.prepareSpringCoachDepth(for: buyer))
        XCTAssertEqual(coach.incumbents[.c]?.player.id, incumbent.id)
        let direct = game.springBidValuation(of: candidate, for: buyer)
        let prepared = game.springBidValuation(of: candidate, for: buyer, coachDepth: coach, freeAgentIDs: [candidate.id])
        XCTAssertEqual(direct.coachPrefers, incumbent.name)
        XCTAssertEqual(prepared, direct)
    }

    func testRivalSpringOfferDoesNotPayStarterMoneyForTheCoachsReserve() throws {
        var (game, user, buyer, _, _, candidate) = try contestedCenter()
        var market = try XCTUnwrap(game.market)
        market.contracts = [:]
        game.draft = nil
        for id in game.clubs.indices where id != user && id != buyer {
            market.dead[id] = Array(repeating: market.cap, count: 4)
        }
        market.freeAgents = [candidate]
        game.market = market
        let starter = game.evaluation(of: candidate, for: buyer)
        let reserve = game.springBidValuation(of: candidate, for: buyer)
        XCTAssertLessThan(Double(reserve.estimate) * 1.13 * 1.09, Double(starter.estimate) * 0.86 * 0.91)

        var forecast = game
        let plan = try forecast.rivalMarketPlan(in: market, priority: [candidate], user: user, limit: 90)
        let offers = plan.searches.filter { $0.club == buyer }.flatMap(\.candidates).filter { $0.playerID == candidate.id }
        // The club may pass, or bid within the reserve price. It never prices the coach's backup as its starter.
        for offer in offers {
            XCTAssertLessThanOrEqual(Double(offer.deal.originalAnnual), Double(reserve.estimate) * 1.13 * 1.09 + 50)
        }
        XCTAssertFalse(plan.inquiries[candidate.id]?.contains { $0.clubID == buyer } ?? false)
    }
}
