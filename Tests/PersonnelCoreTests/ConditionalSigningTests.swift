import XCTest
@testable import PersonnelCore

final class ConditionalSigningTests: XCTestCase {
    func testAnAffordableStarterCanReplaceAnEligibleHigherPaidReserveInTheSameRoom() throws {
        var (game, user, pool, _) = try setupMarket()
        let team = (user + 1) % game.clubs.count
        let incoming = pool[0]
        game.week = 1
        let minimum = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let flexible = try Deal(annual: 38_000, years: 1, guaranteed: 1_000, shape: .even)
        var ledger = try XCTUnwrap(game.market)
        for player in game.clubs[team].players { ledger.contracts[player.id] = minimum }
        let guards = game.clubs[team].players.indices.filter { game.clubs[team].players[$0].position == .og }
        XCTAssertEqual(guards.count, 4)
        func skills(_ grade: Double) -> Skills {
            Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
        }
        for (index, grade) in zip(guards, [67.0, 67.0, 45.0, 62.0]) {
            game.clubs[team].players[index].skills = skills(grade)
        }
        let ordinary = game.clubs[team].players[guards[2]], paid = game.clubs[team].players[guards[3]]
        ledger.contracts[paid.id] = flexible
        ledger.freeAgents = [incoming]
        ledger.dead[team] = []
        ledger.dead[team] = [ledger.cap - ledger.committed(game.clubs[team])]
        game.market = ledger
        func proposal(_ g: Career) throws -> MarketOffer? {
            try g.rivalReplacementSearches(in: XCTUnwrap(g.market), priority: [incoming], user: user)
                .first { $0.club == team }?.candidates.first
        }
        let standard = game.expendableReserve(at: .og, healthy: game.clubs[team].depth(at: .og), seats: 2,
                                              club: game.clubs[team], ledger: ledger)
        XCTAssertEqual(standard?.id, ordinary.id)
        let offer = try XCTUnwrap(proposal(game))
        XCTAssertEqual(offer.playerID, incoming.id)
        XCTAssertEqual(offer.releasing, paid.id)

        var fullyPaid = game
        fullyPaid.market?.contracts[paid.id] = try Deal(annual: 38_000, years: 1, guaranteed: 38_000, shape: .even)
        XCTAssertNil(try proposal(fullyPaid))
        var extended = game
        extended.market?.extensions[paid.id] = minimum
        XCTAssertNil(try proposal(extended))
        var betterReserve = game
        betterReserve.clubs[team].players[guards[3]].skills = skills(99)
        XCTAssertNil(try proposal(betterReserve))
        var affordableWithoutHim = game
        affordableWithoutHim.market?.dead[team] = []
        XCTAssertEqual(try proposal(affordableWithoutHim)?.releasing, ordinary.id)

        let order = game.clubs[user].players.map(\.id)
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[incoming.id]?.releasedPlayerID, paid.id)
        XCTAssertEqual(game.clubs[team].players.count, 53)
        XCTAssertTrue(game.clubs[team].players.contains { $0.id == ordinary.id })
        XCTAssertEqual(game.market?.dead[team]?.first, ledger.dead[team]!.first! + 1_000)
        XCTAssertLessThanOrEqual(game.market!.committed(game.clubs[team]), ledger.cap)
        XCTAssertEqual(game.clubs[user].players.map(\.id), order)
    }

    func testFundedCrossPositionStarterKeepsInsuranceAndConsidersAnAvailableTeammate() throws {
        var (game, user, pool, _) = try setupMarket()
        let team = (user + 1) % game.clubs.count
        let incoming = pool[0]
        game.week = 1
        let minimum = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let flexible = try Deal(annual: 38_000, years: 1, guaranteed: 1_000, shape: .even)
        let protectedPay = try Deal(annual: 38_000, years: 1, guaranteed: 38_000, shape: .even)
        func skills(_ value: Double) -> Skills {
            Skills(power: value, speed: value, technique: value, awareness: value, hands: value, stamina: value)
        }
        for i in game.clubs[team].players.indices {
            let player = game.clubs[team].players[i]
            game.market?.contracts[player.id] = minimum
            if player.position == incoming.position { game.clubs[team].players[i].skills = skills(50) }
        }
        let reserve = try XCTUnwrap(game.clubs[team].depth(at: .lb).last)
        let passer = game.clubs[team].depth(at: .qb)[1]
        game.market?.freeAgents = [incoming]
        var ledger = try XCTUnwrap(game.market)
        ledger.dead[team] = []
        ledger.contracts[reserve.id] = flexible
        ledger.dead[team] = [ledger.cap - ledger.committed(game.clubs[team])]
        game.market = ledger
        func proposal(_ g: Career) throws -> MarketOffer? {
            try g.rivalReplacementSearches(in: XCTUnwrap(g.market), priority: [incoming], user: user)
                .first { $0.club == team }?.candidates.first
        }
        let winning = try XCTUnwrap(proposal(game))
        XCTAssertEqual(winning.playerID, incoming.id)
        XCTAssertEqual(winning.releasing, reserve.id)
        XCTAssertNotNil(winning.releaseTerms)

        var guaranteed = game
        guaranteed.market?.contracts[reserve.id] = protectedPay
        XCTAssertNil(try proposal(guaranteed))
        var internalOption = game
        // Both jobs can already be filled inside the club even though its saved starter is weaker.
        let backups = internalOption.clubs[team].players.indices.filter { internalOption.clubs[team].players[$0].position == incoming.position }.suffix(2)
        for index in backups { internalOption.clubs[team].players[index].skills = skills(99) }
        XCTAssertNil(try proposal(internalOption))

        var insurance = game
        insurance.market?.contracts[reserve.id] = minimum
        insurance.market?.contracts[passer.id] = flexible
        let passing = insurance.clubs[team].players.indices.filter { insurance.clubs[team].players[$0].position == .qb }
        insurance.clubs[team].players[passing[1]].skills = skills(89)
        insurance.clubs[team].players[passing[2]].skills = skills(54)
        var played = PlayerLine()
        played.snaps = 350
        played.attempts = 180
        played.passYards = 1_240
        insurance.statistics[passer.id] = played
        insurance.teamStatistics = [team: [passer.id: played]]
        XCTAssertNil(try proposal(insurance))

        let human = game.clubs[user].players.map(\.id)
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[incoming.id]?.releasedPlayerID, reserve.id)
        XCTAssertEqual(game.market?.dead[team]?.first, ledger.dead[team]!.first! + 1_000)
        XCTAssertTrue(game.clubs[team].depth(at: incoming.position).prefix(2).contains { $0.id == incoming.id })
        XCTAssertEqual(game.clubs[user].players.map(\.id), human)
    }

    func testBackLoadedOfferCanMissTheBudgetOnlyInItsSecondSeason() throws {
        var (game, club, pool, _) = try setupMarket()
        game.market?.phase = .freeAgency
        game.pickRights = [PickRight(year: game.year + 1, round: 1, original: club, owner: club)]
        let player = pool[0]
        let terms = try Deal(annual: 10_000, years: 2, guaranteed: 14_000, shape: .back)
        func outlook() throws -> ContractOutlook {
            try game.contractOutlook(for: player, club: club, deal: terms, extending: false)
        }
        let initial = try outlook()
        game.market?.dead[club] = [0, initial.seasons[1].room + 1]
        let quote = try outlook()
        XCTAssertGreaterThan(quote.seasons[0].room, 0)
        XCTAssertEqual(quote.seasons[1].roomLabel, "Short $1,000")
        XCTAssertFalse(quote.fitsCap)
        let before = game
        XCTAssertThrowsError(try game.makeOffer(to: player.id, deal: terms)) { XCTAssertEqual($0 as? DealError, .overCap) }
        XCTAssertEqual(game, before)
        let tradingPartner = (club + 1) % game.clubs.count
        game.pickRights?[0].owner = tradingPartner
        XCTAssertTrue(try outlook().fitsCap)
        try game.makeOffer(to: player.id, deal: terms)
        XCTAssertEqual(game.market?.offers.first?.deal, terms)
    }

    private func setupMarket() throws -> (Career, Int, [Athlete], Athlete) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        game.week = 2
        let minimum = try Deal(annual: 750, years: 2, guaranteed: 0, shape: .even)
        var market = try XCTUnwrap(game.market)
        for p in game.clubs[user].players { market.contracts[p.id] = minimum }
        for id in game.clubs.indices where id != user { market.dead[id] = [market.cap] }
        let pool = market.freeAgents.filter { $0.position == .og }.prefix(2).map { player in
            var p = player
            p.skills = Skills(power: 94, speed: 94, technique: 94, awareness: 94, hands: 94, stamina: 94)
            return p
        }
        market.freeAgents = pool
        let index = try XCTUnwrap(game.clubs[user].players.lastIndex { $0.position == .og })
        game.clubs[user].players[index].age = 24
        let departing = game.clubs[user].players[index]
        market.contracts[departing.id] = try Deal(annual: 8_000, years: 2, guaranteed: 10_000, shape: .even)
        market.extensions[departing.id] = try Deal(annual: 3_000, years: 1, guaranteed: 2_000, shape: .even)
        game.market = market
        return (game, user, pool, departing)
    }

    func testPendingReleaseSurvivesSaveAndExecutesOnceAcrossCompetingOffers() throws {
        var (game, club, pool, exit) = try setupMarket()
        let deal = try Deal(annual: 60_000, years: 2, guaranteed: 100_000, shape: .back)
        let ledger = try XCTUnwrap(game.market)
        let before = (0..<3).map { ledger.committed(game.clubs[club], year: $0) }
        let option = try XCTUnwrap(game.releaseOptions(for: pool[0], club: club).first { $0.id == exit.id })
        // The departing player's unpaid bonus lands now; his extension starts in the third year (#349).
        XCTAssertEqual(option.charges, [10_000, 0, 2_000])
        XCTAssertEqual(option.healthyAfter, game.clubs[club].depth(at: .og).count)
        try game.makeOffer(to: pool[0].id, deal: deal, releasing: exit.id)
        try game.makeOffer(to: pool[1].id, deal: deal, releasing: exit.id)
        game.prioritizeOffer(to: pool[1].id)
        let disk = CareerDisk(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: disk.directory) }
        try disk.save(game)
        game = try disk.load(game.id)
        XCTAssertTrue(game.clubs[club].players.contains { $0.id == exit.id })
        XCTAssertEqual(game.market?.offers.map(\.releasing), [exit.id, exit.id])
        try game.resolveMarketRound()
        let after = try XCTUnwrap(game.market)
        XCTAssertEqual(game.clubs[club].players.count, 53)
        XCTAssertEqual(after.freeAgents.map(\.id), [pool[0].id])
        XCTAssertEqual(after.signings?[pool[1].id]?.club, club)
        XCTAssertTrue(after.signings?[pool[1].id]?.reason.contains(exit.name) == true)
        XCTAssertEqual(after.reserves?.waivers.map(\.id), [exit.id])
        XCTAssertEqual(after.dead[club], option.charges)
        XCTAssertEqual((0..<3).map { after.committed(game.clubs[club], year: $0) },
                       [before[0] + 47_334, before[1] - 8_000 + deal.salaries[1], before[2] - 1_000])
        XCTAssertTrue(after.news.contains { $0.contains(pool[0].name) && $0.contains("lapsed") })
    }

    func testDeclineWithdrawalAndCounterPreserveTheReserveAndHisContract() throws {
        var (game, club, pool, exit) = try setupMarket()
        let low = try Deal(annual: 750, years: 3, guaranteed: 0, shape: .even)
        try game.makeOffer(to: pool[0].id, deal: low, releasing: exit.id)
        var withdrawn = game
        withdrawn.withdrawOffer(to: pool[0].id)
        try withdrawn.resolveMarketRound()
        XCTAssertEqual(withdrawn.clubs[club], game.clubs[club])
        try game.resolveMarketRound()
        XCTAssertEqual(game.clubs[club], withdrawn.clubs[club])
        XCTAssertEqual(game.market?.contracts[exit.id]?.current, 8_000)
        XCTAssertNil(game.market?.dead[club])
        XCTAssertEqual(game.agentCounter(for: pool[0].id, extending: false)?.releasing, exit.id)
    }

    func testAnExtensionAgreedAfterTheBidRequiresANewReleaseDecision() throws {
        var (game, club, pool, exit) = try setupMarket()
        let high = try Deal(annual: 55_000, years: 1, guaranteed: 51_000, shape: .even)
        try game.makeOffer(to: pool[0].id, deal: high, releasing: exit.id)
        game.market?.extensions[exit.id] = try Deal(annual: 10_000, years: 2, guaranteed: 15_000, shape: .even)
        try game.resolveMarketRound()
        XCTAssertTrue(game.clubs[club].players.contains { $0.id == exit.id })
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == pool[0].id })
        XCTAssertNil(game.market?.dead[club])
        XCTAssertTrue(game.market!.news.contains { $0.contains(pool[0].name) && $0.contains("lapsed") })
    }

    func testFullRivalBidsThroughTheCalendarAndLosingClubKeepsItsReserve() throws {
        var (game, club, pool, exit) = try setupMarket()
        game.week = 1
        let rival = (club + 1) % 32
        game.market?.dead[rival] = []
        let minimum = try Deal(annual: 750, years: 2, guaranteed: 0, shape: .even)
        let weak = Skills(power: 45, speed: 45, technique: 45, awareness: 45, hands: 45, stamina: 45)
        for index in game.clubs[rival].players.indices {
            let id = game.clubs[rival].players[index].id
            game.market?.contracts[id] = minimum
            if game.clubs[rival].players[index].position == .og { game.clubs[rival].players[index].skills = weak }
        }
        game.market?.freeAgents = [pool[0]]
        let low = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        try game.makeOffer(to: pool[0].id, deal: low, releasing: exit.id)
        let original = Set(game.clubs[rival].players.map(\.id))
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[pool[0].id]?.club, rival)
        XCTAssertEqual(game.clubs[rival].depth(at: .og).first?.id, pool[0].id)
        XCTAssertEqual(game.clubs[rival].players.count, 53)
        XCTAssertEqual(original.subtracting(game.clubs[rival].players.map(\.id)).count, 1)
        XCTAssertTrue(game.clubs[club].players.contains { $0.id == exit.id })
        XCTAssertNil(game.market?.dead[club])
        XCTAssertFalse(game.dueForUpgradeReview)
        game.market?.freeAgents.append(pool[1])
        try game.resolveMarketRound()
        XCTAssertNil(game.market?.signings?[pool[1].id])
        game.week = 5
        try game.advanceWeek()
        XCTAssertEqual(game.market?.lastUpgradeReviewWeek, 5)
    }

    func testFutureCapAndHealthyDepthApplyToTheWholeTransactionAndWaiverClaim() throws {
        var (game, club, pool, exit) = try setupMarket()
        let k = try XCTUnwrap(game.clubs[club].depth(at: .k).first)
        let offer = try Deal(annual: 40_000, years: 2, guaranteed: 70_000, shape: .back)
        XCTAssertThrowsError(try game.makeOffer(to: pool[0].id, deal: offer, releasing: k.id)) {
            XCTAssertEqual($0 as? DealError, .replacementUnavailable)
        }
        game.market?.dead[club] = [0, 230_000]
        XCTAssertThrowsError(try game.makeOffer(to: pool[0].id, deal: offer, releasing: exit.id)) {
            XCTAssertEqual($0 as? DealError, .overCap)
        }
        XCTAssertEqual(game.market?.offers, [])
        try game.release(exit.id)
        let next = (club + 1) % 32
        game.userClub = next
        let cut = try XCTUnwrap(game.clubs[next].players.last)
        // Give the claimant room to open a roster spot before testing the claim's future cap check.
        game.market?.dead[next] = []
        try game.release(cut.id)
        let cutCharges = game.market?.dead[next] ?? []
        var constrained = cutCharges + Array(repeating: 0, count: max(0, 3 - cutCharges.count))
        constrained[2] += 254_000
        game.market?.dead[next] = constrained
        XCTAssertThrowsError(try game.claim(exit.id)) { XCTAssertEqual($0 as? DealError, .overCap) }
        game.market?.dead[next] = cutCharges
        try game.claim(exit.id)
        game.settleWaivers()
        XCTAssertTrue(game.clubs[next].players.contains { $0.id == exit.id })
        XCTAssertEqual(game.market?.contracts[exit.id]?.current, 8_000)
        XCTAssertEqual(game.market?.extensions[exit.id]?.guaranteed, 2_000)
        XCTAssertEqual(game.market?.dead[club], [0, 230_000, 0])
    }

    func testRivalPricesItsRenewalWithinEachYearsRoomBeforeLettingAStarterWalk() throws {
        var (game, user, _, _) = try setupMarket()
        let club = (user + 1) % game.clubs.count
        let slot = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.position == .wr })
        game.clubs[club].players[slot].skills = Skills(power: 96, speed: 96, technique: 96, awareness: 96, hands: 96, stamina: 96)
        game.clubs[club].players[slot].age = 27
        let player = game.clubs[club].players[slot]
        var expired = try Deal(annual: 12_000, years: 1, guaranteed: 6_000, shape: .even)
        expired.payYear()
        game.market?.contracts = [player.id: expired]
        game.market?.rights = [player.id: club]
        game.market?.phase = .retention
        game.market?.tagged = [club]
        game.market?.dead[club] = []
        let ledger = try XCTUnwrap(game.market)
        let value = game.evaluation(of: player, for: club, extensionMarket: ledger)
        func terms(_ annual: Int) -> Deal {
            try! Deal(annual: annual, years: 3, guaranteed: annual * 3 / 2, shape: .even)
        }
        let target = Double(value.estimate) * 1.02
        let acceptable = try XCTUnwrap(Evaluation.leastExpensiveTerms(upTo: value.estimate * 112 / 100, terms: terms) {
            Evaluation.appeal(of: $0, to: player, club: game.clubs[club], value: value) >= target
        })
        // How willing the player is to stay sets the chance that talks open (#272).
        let talks = game.rivalRetentionChance(for: player, club: club, market: ledger)
        let draw = try XCTUnwrap((1...200).first { seed in
            var random = RandomSource(seed: UInt64(seed))
            return random.unit() < talks && value.estimate * random.integer(97...112) / 100 >= acceptable.originalAnnual + 500
        })
        game.random = RandomSource(seed: UInt64(draw))
        var funded = game
        try funded.openFreeAgency()
        let original = try XCTUnwrap(funded.market?.contracts[player.id])
        XCTAssertEqual(original.years, 3)
        let budget = original.originalAnnual - 500
        for constrainedYear in 0..<3 {
            var tight = game
            var dead = [0, 0, 0]
            dead[constrainedYear] = game.signingRoom(ledger, club: game.clubs[club], signing: .wr, offset: constrainedYear) - budget
            tight.market?.dead[club] = dead
            try tight.openFreeAgency()
            XCTAssertEqual(tight.market?.contracts[player.id], terms(budget))
            XCTAssertFalse(tight.market!.freeAgents.contains { $0.id == player.id })
            for year in 0..<3 { XCTAssertLessThanOrEqual(tight.market!.committed(tight.clubs[club], year: year), ledger.cap) }
        }
        var unfunded = game
        unfunded.market?.dead[club] = [ledger.cap, ledger.cap, ledger.cap]
        try unfunded.openFreeAgency()
        XCTAssertTrue(unfunded.market!.freeAgents.contains { $0.id == player.id })
        XCTAssertNil(unfunded.market?.contracts[player.id])
    }

    func testRivalPassesOnAnInflatedRepeatTagAndRecordsAFairOne() throws {
        var (game, user, _, _) = try setupMarket()
        let club = (user + 1) % 32
        let slot = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.position == .wr })
        game.clubs[club].players[slot].skills = Skills(power: 96, speed: 96, technique: 96, awareness: 96, hands: 96, stamina: 96)
        let star = game.clubs[club].players[slot]
        var old = try Deal(annual: 150_000, years: 1, guaranteed: 150_000, shape: .even)
        old.payYear()
        game.market?.contracts = [star.id: old]
        game.market?.dead[club] = []
        game.market?.rights = [star.id: club]
        game.market?.tagged = []
        game.market?.phase = .retention
        game.market?.frozenTagPrices = ["WR": 8_000]
        var cheap = try Deal(annual: 1_000, years: 1, guaranteed: 500, shape: .even)
        cheap.payYear()
        var fairLedger = try XCTUnwrap(game.market)
        fairLedger.contracts[star.id] = cheap
        // Skip retention talks so the tag decision is what remains. The chance follows the player's lean (#272).
        let talks = max(game.rivalRetentionChance(for: star, club: club, market: game.market!),
                        game.rivalRetentionChance(for: star, club: club, market: fairLedger))
        for seed in 1...100 {
            var draw = RandomSource(seed: UInt64(seed))
            if draw.unit() >= talks { game.random = RandomSource(seed: UInt64(seed)); break }
        }
        var fair = game
        fair.market?.contracts[star.id] = cheap
        XCTAssertEqual(game.market!.tagPrice(star, clubs: game.clubs), 180_000)
        try game.openFreeAgency()
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == star.id })
        XCTAssertFalse(game.market!.tagged.contains(club))
        XCTAssertTrue(game.market!.news.contains { $0.contains(star.name) && $0.contains("$180.00M") })
        try fair.openFreeAgency()
        XCTAssertEqual(fair.market?.taggedPlayers?[club], star.id)
        XCTAssertEqual(fair.market?.contracts[star.id]?.guaranteed, 8_000)
        XCTAssertTrue(fair.market!.news.contains { $0.contains(star.name) && $0.contains("used its franchise tag") })
    }

    func testCampPricesBothPuntersBeforeReleasingTheGuaranteedReserve() throws {
        var game = Career(seed: 6026)
        let id = game.openings[0]
        try game.acceptJob(id)
        var ledger = try XCTUnwrap(game.market)
        ledger.phase = .camp
        let kicker = try XCTUnwrap(game.clubs[id].players.firstIndex { $0.position == .k })
        let strong = try XCTUnwrap(game.clubs[id].players.firstIndex { $0.position == .p })
        let replacement = try XCTUnwrap(ledger.freeAgents.firstIndex { $0.position == .p })
        let originalKicker = game.clubs[id].players[kicker]
        game.clubs[id].players[kicker] = ledger.freeAgents.remove(at: replacement)
        ledger.freeAgents.append(originalKicker)
        ledger.contracts[originalKicker.id] = nil
        let guaranteed = game.clubs[id].players[kicker].id, expensive = game.clubs[id].players[strong].id
        game.clubs[id].players[strong].skills = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        for p in game.clubs[id].players {
            ledger.contracts[p.id] = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        }
        ledger.contracts[expensive] = try Deal(annual: 2_500, years: 1, guaranteed: 0, shape: .even)
        ledger.dead[id] = [ledger.cap - ledger.committed(game.clubs[id])]
        game.market = ledger
        var impossible = game
        XCTAssertThrowsError(try impossible.setCampProtection(expensive, keep: true))
        XCTAssertEqual(impossible.clubs[id], game.clubs[id])
        let preview = try game.campProjection(for: id)
        try game.completeCampRoster(for: id)
        XCTAssertTrue(game.clubs[id].players.contains { $0.id == guaranteed })
        XCTAssertFalse(game.clubs[id].players.contains { $0.id == expensive })
        XCTAssertEqual(game.clubs[id].depth(at: .k).count, 1)
        XCTAssertEqual(game.clubs[id].players.count, 53)
        XCTAssertEqual(game.market!.cap - game.market!.committed(game.clubs[id]), preview.capRoom)
        XCTAssertGreaterThanOrEqual(preview.capRoom, 0)
    }
}
