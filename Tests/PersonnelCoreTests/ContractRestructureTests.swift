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

    func testQuoteMatchesBookedCapRoomWithPriorBonusAndReserveEntries() throws {
        var (career, club, player) = try careerWithVeteran()
        career.market?.extensions[player.id] = try Deal(annual: 14_000, years: 2, guaranteed: 7_000, shape: .even)
        try career.market?.convertSalary(2_001, for: player.id, club: club, week: 1)
        let team = career.clubs[club]
        career.week = 8
        career.market?.recordActiveWeek(7, clubs: career.clubs)
        career.market?.closeCapYear(career.year - 1, clubs: [team])

        // Older saves can still carry an active player's entry on an injured list.
        var reserves = career.market?.reserves ?? ReserveLists()
        reserves.injured[club] = [player]
        career.market?.reserves = reserves
        let before = try XCTUnwrap(career.market)
        XCTAssertGreaterThan(before.activePayroll?.earnedByClub[club]?[player.id] ?? 0, 0)
        XCTAssertGreaterThan(before.capRollover?.amount(for: club) ?? 0, 0)
        let limit = career.contractRestructureLimit(player.id)
        XCTAssertGreaterThan(limit, 1_113)
        for amount in [2, 1_113, limit] {
            let quote = try career.restructureQuote(for: player.id, amount: amount)
            var posted = before
            try posted.convertSalary(amount, for: player.id, club: club, week: career.week)
            XCTAssertEqual(quote.roomCreated, posted.capRoom(for: team) - before.capRoom(for: team))
            XCTAssertEqual(quote.seasons.count, 5)
            XCTAssertEqual(quote.seasons.map(\.room), (0..<5).map { posted.capRoom(for: team, year: $0) })
            XCTAssertEqual(quote.seasons.first?.capCharge,
                           (posted.contracts[player.id]?.current ?? 0) + posted.scheduledBonus(for: player.id)
                               + (posted.activePayroll?.earnedByClub[club]?[player.id] ?? 0))
            XCTAssertEqual(quote.newGuarantee,
                           amount + (posted.contracts[player.id]?.guaranteed ?? 0) - (before.contracts[player.id]?.guaranteed ?? 0))
            XCTAssertEqual(career.market, before)
        }
    }

    func testCampConversionMatchesPostingAcrossTheCapCutoff() throws {
        var (career, club, player) = try careerWithVeteran()
        let other = try XCTUnwrap(career.clubs.first { $0.id != club })
        var roster = Array(career.clubs[club].players.prefix(53))
        roster.append(contentsOf: other.players.prefix(54 - roster.count))
        XCTAssertEqual(roster.count, 54)
        career.market?.phase = .camp
        for teammate in roster where teammate.id != player.id {
            career.market?.contracts[teammate.id] = try Deal(annual: 5_000, years: 2, guaranteed: 0, shape: .even)
        }
        var reserves = career.market?.reserves ?? ReserveLists()
        reserves.injured[club] = [player]
        career.market?.reserves = reserves
        let before = try XCTUnwrap(career.market)

        // Include an older duplicated assignment, with amounts that leave the salary above or move it below $5m.
        for copies in 1...2 {
            career.clubs[club].players = copies == 1 ? roster : roster + [player]
            let team = career.clubs[club]
            for amount in [3_000, 8_000] {
                let quote = try career.restructureQuote(for: player.id, amount: amount)
                var posted = before
                try posted.convertSalary(amount, for: player.id, club: club, week: 1)
                XCTAssertEqual(quote.roomCreated, posted.capRoom(for: team) - before.capRoom(for: team))
                XCTAssertEqual(quote.seasons.map(\.room), (0..<3).map { posted.capRoom(for: team, year: $0) })
            }
        }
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

    func testTradeBooksAndCapCheckIncludeRestructureAndAutomaticWaiverCharges() throws {
        var career = Career(seed: 4_641)
        let club = career.openings[0]
        try career.acceptJob(club)
        career.market?.phase = .season
        career.week = 3

        let roster = career.clubs[club].players.filter { (career.market?.contracts[$0.id]?.years ?? 0) > 0 }
        let offers = stride(from: 0, to: roster.count, by: 9).lazy.flatMap { index in
            career.tradeOffers(for: TradeAssets(players: [roster[index].id])).offers
        }
        let offer = try XCTUnwrap(offers.first { !(career.tradeRoomReleases($0.proposal) ?? []).isEmpty })
        let proposal = offer.proposal
        let outgoing = try XCTUnwrap(proposal.offered.players.first)
        let reserve = try XCTUnwrap(career.tradeRoomReleases(proposal)?.first)
        career.market?.contracts[reserve.id] = try Deal(annual: 900, years: 2, guaranteed: 500, shape: .even)
        career.market?.bonusProration = [
            outgoing: BonusProration(club: club, charges: [1_000, 2_000]),
            reserve.id: BonusProration(club: offer.club, charges: [200, 300])
        ]

        let year = career.year
        let week = career.week
        var retiredDraw = RandomSource(seed: 4_641)
        let retired = RosterFactory.athlete(id: 880_001, position: .wr, age: 39, level: 65, random: &retiredDraw)
        let closed = InjuryRecord(year: year - 2, week: 5, club: club, expectedWeeks: 3, preseason: false,
                                  followUp: .init(position: .wr, otherStarters: nil, adjustment: 0, clearance: "Week 8"))
        let oldMove = LeagueTransaction(phase: .season, week: 3, summary: "The former club signed the player.",
                                        clubIDs: [club], playerIDs: [outgoing])
        career.retirees = (career.retirees ?? []) + [.init(athlete: retired, clubID: club, year: year - 1)]
        career.injuriesByPlayer = [retired.id: [closed]]
        career.historyArchive.active = career.historyArchive.active ?? [:]
        var transactions = career.market?.transactionSeasons ?? [:]
        transactions[year - 2] = [oldMove]
        career.market?.transactionSeasons = transactions
        career.market?.newsYear = year
        career.market?.newsWeek = week

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(career)
        let file = folder.appendingPathComponent(career.id.uuidString).appendingPathExtension("career")
        let data = try Data(contentsOf: file)
        let envelope = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(envelope["version"] as? Int, 8)
        let reopened = try CareerDisk(directory: folder).resume(career.id)
        XCTAssertNil(reopened.notice)
        XCTAssertEqual(reopened.career.market?.bonusProration, career.market?.bonusProration)
        XCTAssertEqual(reopened.career.market?.transactions(in: year - 2), [oldMove])
        XCTAssertEqual(try reopened.career.medicalArchive.filed[retired.id]?.read(), [closed])
        career = reopened.career

        let books = career.tradeBooks(proposal)
        XCTAssertEqual(books.map(\.club), [club, offer.club])
        XCTAssertEqual(books[1].waived.map(\.id), [reserve.id])
        var traded = career
        try traded.submitTrade(proposal)
        let market = try XCTUnwrap(traded.market)
        XCTAssertEqual(market.remainingBonus(for: outgoing), 0)
        XCTAssertEqual(market.remainingBonus(for: reserve.id), 0)
        for side in books {
            XCTAssertEqual(side.roomAfter, market.capRoom(for: traded.clubs[side.club]))
            XCTAssertEqual(side.nextRoomAfter, market.capRoom(for: traded.clubs[side.club], year: 1))
        }

        try disk.save(traded)
        let restored = try CareerDisk(directory: folder).resume(traded.id)
        XCTAssertNil(restored.notice)
        let ledger = try XCTUnwrap(restored.career.market)
        XCTAssertEqual(ledger.dead, market.dead)
        XCTAssertEqual(ledger.bonusProration, market.bonusProration)
        XCTAssertEqual(ledger.transactions(in: year - 2), [oldMove])
        XCTAssertEqual(ledger.transactions(in: year), market.transactions(in: year))
        XCTAssertTrue(ledger.transactions(in: year)?.contains { $0.playerIDs?.contains(reserve.id) == true } == true)
        for side in books {
            XCTAssertEqual(ledger.capRoom(for: restored.career.clubs[side.club]), side.roomAfter)
            XCTAssertEqual(ledger.capRoom(for: restored.career.clubs[side.club], year: 1), side.nextRoomAfter)
        }

        var tight = career
        var dead = tight.market?.dead[offer.club] ?? []
        if dead.isEmpty { dead = [0] }
        dead[0] += books[1].roomAfter + 1
        tight.market?.dead[offer.club] = dead
        XCTAssertEqual(tight.tradeBooks(proposal)[1].roomAfter, -1)
        let assessment = try tight.assess(proposal)
        XCTAssertFalse(assessment.feasible)
        XCTAssertEqual(assessment.reason, "\(career.clubs[offer.club].name) needs cap room.")
        var rejected = tight
        XCTAssertThrowsError(try rejected.submitTrade(proposal))
        XCTAssertEqual(rejected, tight)
    }

    func testTradeCanFundItsAutomaticWaiverWithAnOutgoingContract() throws {
        var season = Career(seed: 4_641)
        let user = season.openings[0]
        try season.acceptJob(user)
        season.market?.phase = .season
        season.week = 3
        let send = Array(season.clubs[user].players.filter { (season.market?.contracts[$0.id]?.years ?? 0) > 0 }.prefix(2))
        XCTAssertEqual(send.count, 2)
        let pickIDs = season.availablePicks(user).map(\.id)
        XCTAssertFalse(pickIDs.isEmpty)
        let arrivingDeal = try Deal(annual: 900, years: 1, guaranteed: 0, shape: .even)
        for player in send { season.market?.contracts[player.id] = arrivingDeal }

        var chosen: (Career, TradeProposal, Athlete)?
        for rival in season.clubs where rival.id != user && rival.players.count == season.tradeRosterLimit {
            guard let outgoing = rival.players.first(where: {
                $0.position != .qb && (season.market?.contracts[$0.id]?.years ?? 0) > 0
            }) else { continue }
            let proposal = TradeProposal(id: 1, buyer: user, seller: rival.id,
                                         offered: TradeAssets(players: send.map(\.id), picks: pickIDs),
                                         wanted: TradeAssets(players: [outgoing.id]), year: season.year, week: season.week)
            guard let reserve = season.tradeRoomReleases(proposal)?.first else { continue }
            var trial = season
            var ledger = try XCTUnwrap(trial.market)
            ledger.contracts[outgoing.id] = try Deal(annual: 8_000, years: 1, guaranteed: 0, shape: .even)
            ledger.contracts[reserve.id] = try Deal(annual: 900, years: 2, guaranteed: 500, shape: .even)
            ledger.bonusProration = [reserve.id: BonusProration(club: rival.id, charges: [800, 1_600])]
            let room = ledger.capRoom(for: rival)
            guard room >= 0 else { continue }
            var dead = ledger.dead[rival.id] ?? []
            if dead.isEmpty { dead = [0] }
            dead[0] += room
            ledger.dead[rival.id] = dead
            trial.market = ledger
            guard trial.tradeRoomReleases(proposal)?.map(\.id) == [reserve.id] else { continue }
            let assessment = try trial.assess(proposal)
            guard assessment.acceptable, assessment.feasible else { continue }
            chosen = (trial, proposal, reserve)
            break
        }

        let (fixture, proposal, reserve) = try XCTUnwrap(chosen, "A cap-tight rival can afford this complete trade")
        let rival = proposal.seller
        var prepared = fixture
        // A closed medical report for a retiree makes the disk writer use the version 8 archive.
        let year = prepared.year
        let week = prepared.week
        var draw = RandomSource(seed: 4_642)
        let retired = RosterFactory.athlete(id: 880_002, position: .wr, age: 39, level: 65, random: &draw)
        let report = InjuryRecord(year: year - 2, week: 5, club: rival, expectedWeeks: 3, preseason: false,
                                  followUp: .init(position: .wr, otherStarters: nil, adjustment: 0, clearance: "Week 8"))
        prepared.retirees = (fixture.retirees ?? []) + [.init(athlete: retired, clubID: rival, year: year - 1)]
        prepared.injuriesByPlayer = [retired.id: [report]]
        prepared.historyArchive.active = fixture.historyArchive.active ?? [:]
        prepared.market?.newsYear = year
        prepared.market?.newsWeek = week
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(prepared)
        let data = try Data(contentsOf: folder.appendingPathComponent(prepared.id.uuidString).appendingPathExtension("career"))
        let envelope = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(envelope["version"] as? Int, 8)
        let reopened = try disk.resume(prepared.id)
        XCTAssertNil(reopened.notice)
        let career = reopened.career
        XCTAssertEqual(career.market?.bonusProration, prepared.market?.bonusProration)
        XCTAssertEqual(try career.medicalArchive.filed[retired.id]?.read(), [report])
        let preview = try XCTUnwrap(career.tradeBooks(proposal).first { $0.club == rival })
        XCTAssertEqual(preview.roomBefore, 0)
        XCTAssertGreaterThan(preview.roomAfter, 0)
        XCTAssertEqual(preview.waived.map(\.id), [reserve.id])
        var waiverOnly = career
        XCTAssertThrowsError(try waiverOnly.release(reserve.id, from: rival)) { error in
            XCTAssertEqual(error as? DealError, .overCap)
        }
        XCTAssertEqual(waiverOnly, career)

        var traded = career
        do {
            try traded.submitTrade(proposal)
        } catch DealError.overCap {
            XCTFail("The accepted trade hit the standalone waiver cap check.")
            return
        }
        let market = try XCTUnwrap(traded.market)
        XCTAssertFalse(traded.clubs[rival].players.contains { $0.id == reserve.id })
        XCTAssertEqual(market.remainingBonus(for: reserve.id), 0)
        XCTAssertEqual(market.capRoom(for: traded.clubs[rival]), preview.roomAfter)
        XCTAssertEqual(market.capRoom(for: traded.clubs[rival], year: 1), preview.nextRoomAfter)
        XCTAssertEqual(traded.clubs[rival].players.count, preview.rosterAfter)

        try disk.save(traded)
        let savedTrade = try disk.resume(traded.id)
        XCTAssertNil(savedTrade.notice)
        let restored = savedTrade.career
        let ledger = try XCTUnwrap(restored.market)
        XCTAssertEqual(ledger.dead, market.dead)
        XCTAssertEqual(ledger.bonusProration, market.bonusProration)
        XCTAssertEqual(ledger.capRoom(for: restored.clubs[rival]), preview.roomAfter)
        XCTAssertEqual(ledger.capRoom(for: restored.clubs[rival], year: 1), preview.nextRoomAfter)
        XCTAssertFalse(restored.clubs[rival].players.contains { $0.id == reserve.id })
        XCTAssertEqual(restored.clubs[rival].players.count, preview.rosterAfter)
        XCTAssertTrue(ledger.transactions(in: year)?.contains { $0.playerIDs?.contains(reserve.id) == true } == true)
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
        let release = try XCTUnwrap(career.releaseQuote(for: player.id))
        XCTAssertEqual(release.deadCapTotal, quote.seasons.first?.deadIfReleased)
        XCTAssertEqual(release.capRoomNow, ledger.capRoom(for: team))
        XCTAssertEqual(release.capRoomAfter, filing.capRoom(for: withoutPlayer))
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
