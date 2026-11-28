import XCTest
@testable import PersonnelCore

final class ContractTests: XCTestCase {
    func testCounterRemainsNegotiableAndSignsOnlyAfterARealOffer() throws {
        var game = Career(seed: 918)
        let club = game.openings[1]
        try game.acceptJob(club)
        let backup = try XCTUnwrap(game.clubs[club].depth(at: .lb).last)
        try game.release(backup.id)
        let player = try XCTUnwrap(game.market?.freeAgents.filter { $0.position == .wr }.max(by: { $0.grade < $1.grade }))
        let opening = try Deal(annual: 750, years: 4, guaranteed: 0, shape: .back)
        try game.makeOffer(to: player.id, deal: opening)
        try game.resolveMarketRound()
        let reply = try XCTUnwrap(game.agentCounter(for: player.id, extending: false))
        XCTAssertNil(game.market?.contracts[player.id])
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == player.id })
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(game)
        game = try disk.load(game.id)
        XCTAssertEqual(game.agentCounter(for: player.id, extending: false), reply)
        try game.makeOffer(to: player.id, deal: reply.terms)
        XCTAssertNil(game.agentCounter(for: player.id, extending: false))
        XCTAssertNil(game.market?.contracts[player.id])
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.contracts[player.id], reply.terms)
        XCTAssertTrue(game.clubs[club].players.contains { $0.id == player.id })
    }

    func testExtensionCounterRespectsTheOriginalContractAndSigningWindow() throws {
        var game = Career(seed: 115)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.clubs[club].depth(at: .wr).first)
        let old = try Deal(annual: 7_000, years: 1, guaranteed: 2_000, shape: .even)
        game.market?.contracts[player.id] = old
        let opening = try Deal(annual: 750, years: 4, guaranteed: 0, shape: .even)
        try game.negotiateExtension(player.id, deal: opening)
        let reply = try XCTUnwrap(game.agentCounter(for: player.id, extending: true))
        XCTAssertEqual(game.market?.contracts[player.id], old)
        XCTAssertNil(game.market?.extensions[player.id])
        var nextWeek = game
        try nextWeek.advanceWeek()
        XCTAssertNil(nextWeek.agentCounter(for: player.id, extending: true))
        try game.negotiateExtension(player.id, deal: reply.terms)
        XCTAssertEqual(game.market?.extensions[player.id], reply.terms)
        XCTAssertEqual(game.market?.contracts[player.id], old)
        XCTAssertNil(game.agentCounter(for: player.id, extending: true))
    }

    func testAProveItDealCanWinOnOpportunityWhileSecurityCanWinForAnotherPlayer() throws {
        var rng = RandomSource(seed: 1914)
        var featured = RosterFactory.club(id: 0, name: "Coast", firstPlayerID: 1, random: &rng)
        var crowded = RosterFactory.club(id: 1, name: "River", firstPlayerID: 101, random: &rng)
        let starter = try XCTUnwrap(featured.players.firstIndex(where: { $0.position == .qb }))
        featured.players[starter].skills = Skills(power: 96, speed: 75, technique: 96, awareness: 94, hands: 75, stamina: 84)
        let other = try XCTUnwrap(crowded.players.firstIndex(where: { $0.position == .qb }))
        crowded.players[other].skills = Skills(power: 62, speed: 61, technique: 55, awareness: 51, hands: 60, stamina: 64)
        let short = try Deal(annual: 16_000, years: 1, guaranteed: 16_000, shape: .even)
        let long = try Deal(annual: 21_000, years: 4, guaranteed: 45_000, shape: .even)
        let role = Valuation(estimate: 26_000, projectedGrade: 92, expectedRole: 1, fit: "", evidence: "")
        let reserve = Valuation(estimate: 21_000, projectedGrade: 88, expectedRole: 0.48, fit: "", evidence: "")
        var shortPreferences = 0, securityPreferences = 0
        for id in 1...150 {
            var p = RosterFactory.athlete(id: id, position: .wr, age: 26, level: 92, random: &rng)
            let shortAppeal = Evaluation.appeal(of: short, to: p, club: featured, value: role)
            let longAppeal = Evaluation.appeal(of: long, to: p, club: crowded, value: reserve)
            if shortAppeal > longAppeal { shortPreferences += 1 }
            p.age = 32
            if Evaluation.appeal(of: long, to: p, club: crowded, value: reserve) >
                Evaluation.appeal(of: short, to: p, club: featured, value: role) { securityPreferences += 1 }
        }
        XCTAssertGreaterThan(shortPreferences, 0)
        XCTAssertLessThan(shortPreferences, 150)
        XCTAssertGreaterThan(securityPreferences, 100)
    }

    func testMoneyShapesAndReleaseGuarantees() throws {
        for (shape, owed) in [(SalaryShape.front, 0), (.even, 2_000), (.back, 4_000)] {
            var deal = try Deal(annual: 10_000, years: 3, guaranteed: 12_000, shape: shape)
            XCTAssertEqual(deal.salaries.reduce(0,+), 30_000)
            deal.payYear()
            XCTAssertEqual(deal.releaseCharges.reduce(0,+), owed)
        }
        XCTAssertThrowsError(try Deal(annual: 10_000, years: 2, guaranteed: 25_000, shape: .even))
    }

    func testRosterAndCapChecksAndMarketSigning() throws {
        var career = Career(seed: 918)
        let id = career.openings[1]
        try career.acceptJob(id)
        let p = try XCTUnwrap(career.market?.freeAgents[0])
        let deal = try Deal(annual: 8_500, years: 1, guaranteed: 8_500, shape: .even)
        XCTAssertThrowsError(try career.makeOffer(to: p.id, deal: deal))
        let expendable = try XCTUnwrap(career.clubs[id].depth(at: .lb).last)
        let before = try XCTUnwrap(career.market).committed(career.clubs[id])
        let old = try XCTUnwrap(career.market?.contracts[expendable.id])
        try career.release(expendable.id)
        let after = try XCTUnwrap(career.market).committed(career.clubs[id])
        XCTAssertEqual(after, before - old.current + old.releaseCharges[0])
        let reserve = try XCTUnwrap(career.market?.freeAgents.min { $0.grade < $1.grade })
        let guarantee = try Deal(annual: 12_000, years: 1, guaranteed: 12_000, shape: .even)
        try career.makeOffer(to: reserve.id, deal: guarantee)
        try career.resolveMarketRound()
        XCTAssertTrue(career.clubs[id].players.contains { $0.id == reserve.id })
        XCTAssertFalse(career.market!.freeAgents.contains { $0.id == reserve.id })
        XCTAssertEqual(career.market?.contracts[reserve.id], guarantee)
    }

    func testPriorityAndFallbackBidsRespectTheRosterPlan() throws {
        var career = Career(seed: 918)
        let club = career.openings[1]
        try career.acceptJob(club)
        for p in career.clubs[club].depth(at: .lb).suffix(2) { try career.release(p.id) }
        let punters = career.market!.freeAgents.filter { $0.position == .p }.sorted { $0.grade < $1.grade }
        let first = punters[0], second = punters[1]
        let terms = try Deal(annual: 8_000, years: 1, guaranteed: 8_000, shape: .even)
        try career.makeOffer(to: second.id, deal: terms, fallback: true)
        try career.makeOffer(to: first.id, deal: terms)
        career.prioritizeOffer(to: first.id)
        XCTAssertEqual(career.market?.offers.map(\.playerID), [first.id, second.id])

        var withdrawn = career
        withdrawn.withdrawOffer(to: first.id)
        try withdrawn.resolveMarketRound()
        XCTAssertTrue(withdrawn.clubs[club].players.contains { $0.id == second.id })

        try career.resolveMarketRound()
        XCTAssertTrue(career.clubs[club].players.contains { $0.id == first.id })
        XCTAssertTrue(career.market!.freeAgents.contains { $0.id == second.id })
        XCTAssertLessThanOrEqual(career.market!.committed(career.clubs[club]), 255_000)
    }
}
