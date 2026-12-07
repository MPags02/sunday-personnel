import XCTest
@testable import PersonnelCore

final class ActiveSalaryTests: XCTestCase {
    func testCustomScheduleProratesSalaryAndKeepsTheCalendarAfterReload() throws {
        for weeks in [4, 34] {
            let headline = try Deal(annual: weeks * 1_000, years: 1, guaranteed: 600, shape: .even)
            let midpoint = weeks / 2 + 1
            let signed = try headline.starting(in: midpoint, guaranteeIsCash: true, regularSeasonWeeks: weeks)
            var restored = try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(signed))
            XCTAssertEqual(restored.current, weeks * 500)
            XCTAssertEqual(restored.tagCapNumber, weeks * 500)
            XCTAssertEqual(restored.earnSalary(through: midpoint), 1_000)
            XCTAssertEqual(restored.earnSalary(through: weeks), weeks * 500 - 1_000)
            XCTAssertEqual(restored.current, 0)

            var playoff = try headline.starting(in: weeks + 1, guaranteeIsCash: true, regularSeasonWeeks: weeks)
            XCTAssertNil(playoff.tagCapNumber)
            XCTAssertEqual(playoff.earnSalary(through: weeks), 0)
            XCTAssertEqual(playoff.earnSalary(through: weeks + 1), 600)

            let rate = DevelopmentalPay.practice
            let installments = (midpoint...weeks).map { rate.pay(in: $0, regularSeasonWeeks: weeks) }
            XCTAssertEqual(installments.reduce(0, +), rate.remaining(from: midpoint, regularSeasonWeeks: weeks))
        }
    }

    func testPostseasonSigningCannotSetTheRegularSalaryMarketWithUnpayableMoney() throws {
        var game = Career(seed: 731)
        let player = try XCTUnwrap(game.clubs[0].depth(at: .s).first)
        let band = "\(player.position.rawValue)-\(player.grade / 8)"
        let headline = try Deal(annual: 100_000, years: 1, guaranteed: 15_000, shape: .even)
        var rental = try headline.starting(in: 19, guaranteeIsCash: true)
        game.market?.contracts = [player.id: rental]
        game.updateComparables()
        XCTAssertNil(game.market?.comparables?[band])
        XCTAssertEqual(game.market?.tagSalaryAverages(clubs: game.clubs)[player.position.rawValue], 0)
        rental.payYear()
        game.market?.contracts[player.id] = rental
        XCTAssertLessThan(game.market!.tagPrice(player, clubs: game.clubs), 1_000)

        let twoYears = try Deal(annual: 18_000, years: 2, guaranteed: 9_000, shape: .back)
        var future = try twoYears.starting(in: 19, guaranteeIsCash: true)
        let regularSalary = try XCTUnwrap(twoYears.salaries.last)
        for _ in 0..<2 {
            game.market?.contracts[player.id] = future
            game.updateComparables()
            XCTAssertEqual(game.market?.comparables?[band]?.median, regularSalary)
            XCTAssertEqual(game.market?.tagPrice(player, clubs: game.clubs), regularSalary * 120 / 100)
            future.payYear()
        }
    }

    func testOpeningDayUsesFullSalaryAndPostseasonOnlyUsesPayableCash() throws {
        var game = Career(seed: 290)
        let team = game.openings[0]
        try game.acceptJob(team)
        let p = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .lb })
        let exit = try XCTUnwrap(game.clubs[team].depth(at: .lb).last)
        let terms = try Deal(annual: 18_000, years: 1, guaranteed: 12_000, shape: .even)
        XCTAssertEqual(try game.contractOutlook(for: p, club: team, deal: terms, extending: false, releasing: exit.id).seasons[0].salary, 18_000)
        let cheap = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        for own in game.clubs[team].players { game.market?.contracts[own.id] = cheap }
        for rival in game.clubs where rival.id != team { game.market?.dead[rival.id] = [255_000] }
        game.market?.recordActiveWeek(18, clubs: game.clubs)
        game.week = 19
        let before = game.market!.committed(game.clubs[team])
        let future = try Deal(annual: 18_000, years: 2, guaranteed: 9_000, shape: .even)
        let projected = try game.contractOutlook(for: p, club: team, deal: future, extending: false, releasing: exit.id)
        XCTAssertEqual(projected.remainingSalaryWeeks, 0)
        XCTAssertEqual(projected.seasons.map(\.salary), [0, 18_000])
        XCTAssertEqual(projected.seasons.map(\.guaranteeAfterSeason), [9_000, 0])
        let futureTerms = try future.starting(in: game.week, guaranteeIsCash: true)
        var higherHeadline = future
        higherHeadline.salaries[0] *= 2
        let v = game.evaluation(of: p, for: team)
        let other = try higherHeadline.starting(in: game.week, guaranteeIsCash: true)
        XCTAssertEqual(Evaluation.appeal(of: futureTerms, to: p, club: game.clubs[team], value: v),
                       Evaluation.appeal(of: other, to: p, club: game.clubs[team], value: v))
        let empty = try Deal(annual: 100_000, years: 1, guaranteed: 0, shape: .even)
        try game.makeOffer(to: p.id, deal: empty, releasing: exit.id)
        try game.resolveMarketRound()
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == p.id })
        XCTAssertTrue(game.clubs[team].players.contains { $0.id == exit.id })
        let counter = try XCTUnwrap(game.agentCounter(for: p.id, extending: false))
        let counterValue = game.evaluation(of: p, for: team, releasing: exit.id)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: counter.terms, to: p, club: game.clubs[team], value: counterValue),
                                    game.market!.acceptanceTarget(for: counterValue))
        try game.makeOffer(to: p.id, deal: terms, releasing: exit.id)
        try game.resolveMarketRound()
        let signed = try XCTUnwrap(game.market?.signings?[p.id])
        XCTAssertEqual(signed.terms.current, 12_000)
        XCTAssertEqual(game.market?.contracts[p.id]?.current, 0)
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[team]?[p.id], 12_000)
        XCTAssertEqual(game.market?.activePayroll?.throughWeek, 18)
        try game.release(p.id)
        XCTAssertEqual(game.market!.committed(game.clubs[team]), before + 12_000)
    }

    func testClaimDoesNotTransferAWeekThatPassedOnWaivers() throws {
        var game = Career(seed: 184)
        let buyer = game.openings[0], seller = (buyer + 1) % game.clubs.count
        try game.acceptJob(buyer)
        let slot = try XCTUnwrap(game.clubs[seller].players.lastIndex { $0.position == .lb })
        game.clubs[seller].players[slot].age = 24
        let player = game.clubs[seller].players[slot]
        let exit = try XCTUnwrap(game.clubs[buyer].depth(at: .lb).last)
        game.market?.contracts[player.id] = try Deal(annual: 3_600, years: 1, guaranteed: 3_600, shape: .even)
        for t in game.clubs where t.id != buyer && t.id != seller { game.market?.dead[t.id] = [255_000] }
        for week in 1...5 { game.market?.recordActiveWeek(week, clubs: game.clubs) }
        let oldDead = game.market?.dead[seller]?.first ?? 0
        try game.release(player.id, from: seller)
        game.market?.recordActiveWeek(6, clubs: game.clubs)
        game.week = 7
        try game.claim(player.id, releasing: exit.id)
        game.settleWaivers()
        XCTAssertTrue(game.clubs[buyer].players.contains { $0.id == player.id })
        XCTAssertEqual(game.market?.contracts[player.id]?.current, 2_400)
        XCTAssertEqual(game.market?.dead[seller]?.first, oldDead + 200)
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[seller]?[player.id], 1_000)
        XCTAssertNil(game.market?.activePayroll?.earnedByClub[buyer]?[player.id])
        game.market?.recordActiveWeek(7, clubs: game.clubs)
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[buyer]?[player.id], 200)
    }

    func testReleasedVeteranCanReSignWithoutRefundingHisCompletedWeeks() throws {
        var game = Career(seed: 183)
        let team = game.openings[0]
        try game.acceptJob(team)
        let index = try XCTUnwrap(game.clubs[team].players.lastIndex { $0.position == .s })
        game.clubs[team].players[index].age = 30
        let p = game.clubs[team].players[index]
        game.market?.contracts[p.id] = try Deal(annual: 18_000, years: 1, guaranteed: 0, shape: .even)
        for club in game.clubs where club.id != team { game.market?.dead[club.id] = [255_000] }
        for week in 1...8 { game.market?.recordActiveWeek(week, clubs: game.clubs) }
        game.week = 9
        let original = game.market!.committed(game.clubs[team])
        try game.release(p.id)
        XCTAssertEqual(game.market!.committed(game.clubs[team]), original - 10_000)
        let newTerms = try Deal(annual: 18_000, years: 1, guaranteed: 10_000, shape: .even)
        try game.makeOffer(to: p.id, deal: newTerms)
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[p.id]?.club, team)
        XCTAssertEqual(game.market!.committed(game.clubs[team]), original)
        game.market?.recordActiveWeek(9, clubs: game.clubs)
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[team]?[p.id], 9_000)
        XCTAssertEqual(game.market?.contracts[p.id]?.current, 9_000)
    }

    func testTradeAndReleaseLeaveEarnedWeeksWithEachEmployer() throws {
        var game = Career(seed: 4812)
        let seller = game.openings[0], buyer = (seller + 1) % game.clubs.count
        try game.acceptJob(seller)
        let a = try XCTUnwrap(game.clubs[seller].depth(at: .lb).last)
        let b = try XCTUnwrap(game.clubs[buyer].depth(at: .lb).last)
        let terms = try Deal(annual: 18_000, years: 2, guaranteed: 24_000, shape: .even)
        game.market?.contracts[a.id] = terms
        game.market?.contracts[b.id] = try Deal(annual: 3_600, years: 1, guaranteed: 0, shape: .even)
        func bill(_ g: Career, _ club: Int) -> Int { g.market!.committed(g.clubs[club]) }
        let original = [bill(game, seller), bill(game, buyer)]
        for week in 1...6 { game.market?.recordActiveWeek(week, clubs: game.clubs) }
        XCTAssertEqual([bill(game, seller), bill(game, buyer)], original)
        game.week = 7
        let offer = TradeProposal(id: 414, buyer: buyer, seller: seller, offered: TradeAssets(players: [b.id]),
                                  wanted: TradeAssets(players: [a.id]), year: game.year, week: game.week)
        game.tradeInbox = [offer]
        try game.submitTrade(offer)
        XCTAssertEqual(bill(game, seller), original[0] - 9_600)
        XCTAssertEqual(bill(game, buyer), original[1] + 9_600)
        XCTAssertTrue(game.clubs[buyer].players.contains { $0.id == a.id })
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[seller]?[a.id], 6_000)
        XCTAssertEqual(game.market?.contracts[a.id]?.current, 12_000)
        XCTAssertEqual(game.market?.contracts[a.id]?.guaranteed, 18_000)
        game.market?.recordActiveWeek(7, clubs: game.clubs)
        game.market?.recordActiveWeek(7, clubs: game.clubs)
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[buyer]?[a.id], 1_000)
        // The unpaid signing bonus, including next season's share, speeds up onto this year's cap (#349).
        XCTAssertEqual(game.market?.contracts[a.id]?.releaseCharges, [17_000, 0])
        XCTAssertTrue(game.market!.contracts[a.id]!.matchesSigning(terms))
        let priorDead = game.market?.dead[buyer] ?? []
        try game.release(a.id, from: buyer)
        XCTAssertEqual(game.market!.dead[buyer]![0], (priorDead.first ?? 0) + 17_000)
        XCTAssertEqual(bill(game, buyer), original[1] + 9_600 + 6_000)
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[seller]?[a.id], 6_000)
    }

    func testLastWeekLegacyCutKeepsBookedRoomAndReopeningCannotRepeatIt() throws {
        var game = Career(seed: 1731)
        let team = game.openings[0]
        try game.acceptJob(team)
        let p = try XCTUnwrap(game.clubs[team].depth(at: .s).first)
        game.market?.contracts[p.id] = try Deal(annual: 31_080, years: 1, guaranteed: 0, shape: .even)
        game.week = 18
        game.market?.activePayroll = nil
        let oldBill = game.market!.committed(game.clubs[team])
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(game)
        var loaded = try disk.load(game.id)
        XCTAssertEqual(loaded.market!.committed(loaded.clubs[team]), oldBill)
        XCTAssertEqual(loaded.market?.contracts[p.id]?.current, 1_727)
        try loaded.release(p.id)
        XCTAssertEqual(loaded.market!.committed(loaded.clubs[team]), oldBill - 1_727)
        try disk.save(loaded)
        let again = try disk.load(game.id)
        XCTAssertEqual(again.market?.activePayroll, loaded.market?.activePayroll)
        XCTAssertEqual(again.market!.committed(again.clubs[team]), oldBill - 1_727)
    }

    func testLateSigningHonorsCashGuaranteeAndPaysOnlyTheRemainingWeeks() throws {
        var game = Career(seed: 307)
        let team = game.openings[0]
        try game.acceptJob(team)
        for week in 1...12 { game.market?.recordActiveWeek(week, clubs: game.clubs) }
        game.week = 13
        let incoming = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .lb })
        let outgoing = try XCTUnwrap(game.clubs[team].depth(at: .lb).last)
        let terms = try Deal(annual: 18_000, years: 1, guaranteed: 6_000, shape: .even)
        let budget = try game.contractOutlook(for: incoming, club: team, deal: terms, extending: false, releasing: outgoing.id)
        XCTAssertEqual(budget.seasons.first?.salary, 6_000)
        XCTAssertEqual(budget.remainingSalaryWeeks, 6)
        let excess = try Deal(annual: 18_000, years: 1, guaranteed: 6_001, shape: .even)
        XCTAssertThrowsError(try game.makeOffer(to: incoming.id, deal: excess, releasing: outgoing.id))
        try game.makeOffer(to: incoming.id, deal: terms, releasing: outgoing.id)
        try game.resolveMarketRound()
        let signed = try XCTUnwrap(game.market?.signings?[incoming.id])
        XCTAssertEqual(signed.club, team)
        XCTAssertEqual(signed.terms.current, 6_000)
        XCTAssertEqual(signed.terms.guaranteed, 6_000)
        XCTAssertEqual(signed.terms.originalAnnual, 18_000)
        XCTAssertEqual(signed.terms.annualOffer.guaranteed, 18_000)
        game.market?.recordActiveWeek(13, clubs: game.clubs)
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[team]?[incoming.id], 1_000)
        XCTAssertEqual(game.market?.contracts[incoming.id]?.guaranteed, 5_000)
        XCTAssertTrue(game.market!.contracts[incoming.id]!.matchesSigning(signed.terms))
        for week in 14...18 { game.market?.recordActiveWeek(week, clubs: game.clubs) }
        XCTAssertEqual(game.market?.activePayroll?.earnedByClub[team]?[incoming.id], 6_000)
        XCTAssertEqual(game.market?.contracts[incoming.id]?.current, 0)
    }
}
