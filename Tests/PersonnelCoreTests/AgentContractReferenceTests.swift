import XCTest
@testable import PersonnelCore

final class AgentContractReferenceTests: XCTestCase {
    func testChangingOnlyTheScoutingDirectorKeepsTheSameAgentTermsAndOutcome() throws {
        var career = Career(seed: 19674)
        let club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        // The league can hire the public finalists during spring. Supply a distinct
        // director for this comparison so both bids still use the same settled spring market.
        var office = try XCTUnwrap(career.staffOffice)
        var candidate = try XCTUnwrap(career.staffMember(.scouting, club: club))
        candidate.id = office.nextID
        office.nextID += 1
        candidate.specialty = .ot
        candidate.evaluation = candidate.evaluation < 75 ? 90 : 50
        office.candidates.append(candidate)
        career.staffOffice = office
        let original = career
        try career.hire(candidate.id, for: .scouting)
        career.random = original.random
        XCTAssertNotEqual(original.staffMember(.scouting, club: club)?.id, career.staffMember(.scouting, club: club)?.id)
        let terms = try Deal(annual: 2_350, years: 2, guaranteed: 2_350, shape: .even)
        // A free agent whose club estimate moves with the new director, who can receive this offer, and whose agent
        // answers it in the first round by signing or countering.
        let player = try XCTUnwrap(original.market?.freeAgents.first { p in
            guard original.evaluation(of: p, for: club).estimate != career.evaluation(of: p, for: club).estimate else { return false }
            var trial = original
            guard (try? trial.makeOffer(to: p.id, deal: terms)) != nil, (try? trial.resolveMarketRound()) != nil else { return false }
            return trial.clubs[club].players.contains { $0.id == p.id } || trial.market?.counters?[p.id] != nil
        })
        let local = original.evaluation(of: player, for: club)
        let revised = career.evaluation(of: player, for: club)
        XCTAssertNotEqual(local.estimate, revised.estimate)
        let first = original.agentEvaluation(of: player, for: club)
        let second = career.agentEvaluation(of: player, for: club)
        XCTAssertEqual(first.estimate, second.estimate)
        XCTAssertEqual(first.expectedRole, second.expectedRole)
        var before = original
        try before.makeOffer(to: player.id, deal: terms)
        try career.makeOffer(to: player.id, deal: terms)
        try before.resolveMarketRound()
        try career.resolveMarketRound()
        let signed = before.clubs[club].players.contains { $0.id == player.id }
        XCTAssertEqual(signed, career.clubs[club].players.contains { $0.id == player.id })
        let counter = before.market?.counters?[player.id]
        XCTAssertEqual(counter, career.market?.counters?[player.id])
        XCTAssertTrue(signed || counter != nil)
    }

    func testAgentSeesDestinationCompetitionAndRealGuarantees() throws {
        var career = Career(seed: 19674)
        let club = career.openings[1]
        try career.acceptJob(club)
        let receiver = try XCTUnwrap(career.clubs[club].depth(at: .wr).last)
        let destination = (club + 1) % career.clubs.count
        career.clubs[destination].players.removeAll { $0.position == .wr }
        let open = career.agentEvaluation(of: receiver, for: destination)
        let crowded = career.agentEvaluation(of: receiver, for: club)
        XCTAssertGreaterThan(open.expectedRole, crowded.expectedRole)
        let offer = try Deal(annual: 6_000, years: 3, guaranteed: 3_000, shape: .even)
        let secure = try Deal(annual: 6_000, years: 3, guaranteed: 18_000, shape: .even)
        let first = Evaluation.assess(offer, for: receiver, club: career.clubs[destination], value: open)
        let longer = Evaluation.assess(secure, for: receiver, club: career.clubs[destination], value: open)
        let reserve = Evaluation.assess(offer, for: receiver, club: career.clubs[club], value: crowded)
        XCTAssertGreaterThan(longer.total, first.total)
        XCTAssertGreaterThan(first.role, reserve.role)
    }

    func testRivalCanDeclineAnAgentPriceAboveItsOwnCeiling() throws {
        let game = Career(seed: 43681)
        let club = game.clubs[0], market = try XCTUnwrap(game.market)
        let receiver = try XCTUnwrap(club.depth(at: .wr).first)
        let opening = try Deal(annual: 3_000, years: 1, guaranteed: 3_000, shape: .even)
        let local = Valuation(estimate: 4_000, projectedGrade: 88, expectedRole: 0.9, fit: "", evidence: "")
        let premium = Valuation(estimate: 25_000, projectedGrade: 90, expectedRole: 0.9, fit: "", evidence: "")
        let rejected = RivalMarketSearch.startingOffer(opening, player: receiver, club: club, gradeOfIncumbent: 60,
            value: local, agent: premium, funding: [35_000,35_000,35_000], market: market)
        XCTAssertEqual(rejected.priority, 0)
        XCTAssertEqual(rejected.deal, opening)
        let funded = RivalMarketSearch.startingOffer(opening, player: receiver, club: club, gradeOfIncumbent: 60,
            value: local, agent: local, funding: [35_000,35_000,35_000], market: market)
        XCTAssertGreaterThan(funded.priority, 0)
        XCTAssertLessThanOrEqual(funded.deal.originalAnnual, local.estimate)
    }
}
