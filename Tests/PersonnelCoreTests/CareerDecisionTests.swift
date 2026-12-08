import XCTest
@testable import PersonnelCore

final class CareerDecisionTests: XCTestCase {
    func testNewGMInheritsOnePlayedSeasonAndEveryClubMadeItsOwnOffseasonDecisions() throws {
        let game = try Career.firstAppointment(seed: 826529)
        let previous = try XCTUnwrap(game.history.first)
        let market = try XCTUnwrap(game.market)
        let tape = try XCTUnwrap(game.filmArchive)
        XCTAssertEqual(previous.year, 2025)
        XCTAssertEqual(game.history.count, 1)
        XCTAssertNil(game.userClub)
        XCTAssertEqual(game.staffOffice?.jobs, [])
        XCTAssertEqual(game.gmHistory.tenures.count, 0)
        XCTAssertEqual(game.year, 2026)
        XCTAssertEqual(game.week, 1)
        XCTAssertEqual(Set(game.openings).count, 3)
        XCTAssertEqual(game.leagueGameSeasons?[2025]?.count, 272)
        XCTAssertEqual(tape.count, 285)
        XCTAssertEqual(Set(tape.map(\.fixture)).count, tape.count)
        XCTAssertTrue(tape.allSatisfy { $0.year == previous.year && $0.gameBook != nil })
        for club in game.clubs {
            XCTAssertEqual(club.players.count, 53)
            XCTAssertLessThanOrEqual(market.committed(club), market.adjustedCap(for: club.id),
                                     "\(club.name) must fit its opening roster under its cap including rollover")
            XCTAssertEqual(tape.filter { $0.week <= 18 && ($0.home == club.id || $0.away == club.id) }.count, 17)
            XCTAssertNotNil(game.openingDepthReports?[club.id])
        }
        var outsideOffice = game
        XCTAssertThrowsError(try outsideOffice.advanceWeek())
        XCTAssertThrowsError(try outsideOffice.resolveMarketRound())
        for club in game.openings {
            var accepted = game
            try accepted.acceptJob(club)
            let tenure = try XCTUnwrap(accepted.gmHistory.tenures.first)
            XCTAssertEqual(tenure.firstYear, 2026)
            XCTAssertEqual(tenure.regularSeason, "No games played")
            XCTAssertEqual(accepted.clubFilmArchive.filter { $0.week <= 18 }.count, 17)
            XCTAssertTrue(accepted.clubFilmArchive.contains { $0.week == 22 })
            XCTAssertEqual(accepted.lastSeasonRecord(for: club), previous.standings.first { $0.id == club }?.label)
            XCTAssertEqual(accepted.lastSeasonWins(for: club), previous.standings.first { $0.id == club }?.wins)
            try accepted.advanceWeek()
            XCTAssertEqual(accepted.week, 2)
            XCTAssertEqual(accepted.history, game.history)
        }
    }

    func testInterviewDescribesTheInheritedRosterAndMostRecentFinish() throws {
        var game = Career(seed: 31)
        let group = game.clubs.map { game.interviewQuestions(for: $0.id) }
        XCTAssertTrue(group.allSatisfy { $0.count <= 2 })
        let reports = group.flatMap { $0 }
        XCTAssertTrue(reports.contains { $0.contains("starts ahead of") })
        XCTAssertTrue(reports.contains { $0.contains("approaching free agency") })
        XCTAssertTrue(reports.contains { $0.contains("team control") })
        // Each item of the brief carries a headline that names the call the GM will face once he accepts.
        for club in game.clubs.map(\.id) {
            let brief = game.interviewBrief(for: club)
            XCTAssertEqual(brief.map(\.detail), game.interviewQuestions(for: club))
            XCTAssertTrue(brief.allSatisfy { $0.headline.hasSuffix("?") && !$0.headline.contains("\u{2014}") })
        }
        let user = game.openings[0]
        XCTAssertEqual(game.lastSeasonWins(for: user), game.offices[user].lastWins)
        try game.acceptJob(user)
        for _ in 1...22 { try game.advanceWeek() }
        let finish = try XCTUnwrap(game.history.last?.standings.first { $0.id == user })
        game.offices[user].lastWins = finish.wins + 1
        XCTAssertEqual(game.lastSeasonWins(for: user), finish.wins)
    }

    func testOwnerJudgesThePlayoffResultAgainstTheMandate() {
        var office = JobOpening(id: 0, lastWins: 9, targetWins: 10, patience: 2, reason: "", coach: "")
        XCTAssertTrue(office.evaluate(wins: 9, losses: 8, lastPlayoffWeek: 19, champion: false).met)
        XCTAssertFalse(office.evaluate(wins: 10, losses: 7, lastPlayoffWeek: 0, champion: false).met)
        office.targetWins = 12
        XCTAssertFalse(office.evaluate(wins: 14, losses: 3, lastPlayoffWeek: 20, champion: false).met)
        XCTAssertTrue(office.evaluate(wins: 9, losses: 8, lastPlayoffWeek: 22, champion: true).met)
    }
    func testDismissalKeepsLeagueAndAllowsAnotherJob() throws {
        var game = Career(seed: 781)
        XCTAssertNil(game.vacancyOwnerDecision)
        let first = game.openings[0]
        try game.acceptJob(first)
        game.offices[first].targetWins = 17
        game.offices[first].patience = 1
        for _ in 1...22 { try game.advanceWeek() }
        let title = game.history.last?.champion
        try game.openRetention()
        XCTAssertNil(game.userClub)
        XCTAssertFalse(game.openings.contains(first))
        let decision = try XCTUnwrap(game.vacancyOwnerDecision)
        XCTAssertTrue(decision.contains(game.clubs[first].name))
        XCTAssertTrue(decision.contains("Reach the conference final"))
        XCTAssertTrue(decision.contains("1-season review"))
        var otherDeparture = game
        otherDeparture.staffOffice?.jobs.append("Departed voluntarily.")
        XCTAssertNil(otherDeparture.vacancyOwnerDecision)
        let second = try XCTUnwrap(game.openings.first)
        try game.acceptJob(second)
        XCTAssertNil(game.vacancyOwnerDecision)
        XCTAssertEqual(game.history.last?.champion, title)
        XCTAssertEqual(game.market?.phase, .retention)
        XCTAssertTrue(game.staffOffice!.jobs.contains { $0.contains("Dismissed") })
        game.retireGM()
        XCTAssertEqual(game.staffOffice?.retired, true)
        XCTAssertEqual(game.staffOffice?.jobs.suffix(2), ["\(game.personnelYear) · Hired by \(game.clubs[second].name).",
                                                        "\(game.personnelYear) · Retired as GM of \(game.clubs[second].name)."])
    }

    func testRetiredArchiveKeepsThePersonnelYearAndOnlyRepairsAProvenSpringDate() throws {
        var game = Career(seed: 115)
        let club = game.openings[0]
        try game.acceptJob(club)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        for phase in [LeaguePhase.season, .review, .retention, .freeAgency, .draft, .camp] {
            var retired = game
            retired.market?.phase = phase
            retired.retireGM()
            let spring = ![LeaguePhase.season, .review].contains(phase)
            let expected = "\(game.year + (spring ? 1 : 0)) · Retired as GM of \(game.clubs[club].name)."
            XCTAssertEqual(retired.staffOffice?.jobs.last, expected)
            if spring { retired.staffOffice?.jobs[1] = "\(game.year) · Retired as GM of \(game.clubs[club].name)." }
            try disk.save(retired)
            let reopened = try disk.load(retired.id)
            XCTAssertEqual(reopened.staffOffice?.jobs, [game.staffOffice!.jobs[0], expected])
        }
        var partial = game
        partial.market?.phase = .camp
        partial.staffOffice?.retired = true
        partial.staffOffice?.jobs.append("Earlier appointment date unavailable.")
        partial.restoreSpringRetirementDate()
        XCTAssertEqual(partial.staffOffice?.jobs.last, "Earlier appointment date unavailable.")
    }

    func testFranchiseTagQuoteProtectsRookieAndRosterRoomBeforeConfirming() throws {
        var game = Career(seed: 19674)
        let club = game.openings[1]
        try game.acceptJob(club)
        while !game.seasonEnded { try game.advanceWeek() }
        try game.openRetention()
        // The club's most expensive affordable tag, and a teammate whose tag costs enough less to fit after a $650,000 overrun.
        var quotes: [(player: Athlete, price: Int)] = []
        for candidate in game.clubs[club].players {
            guard let quote = game.franchiseTagQuote(for: candidate), quote.roomAfter > 0 else { continue }
            quotes.append((candidate, quote.price))
        }
        quotes.sort { (a: (player: Athlete, price: Int), b: (player: Athlete, price: Int)) -> Bool in
            a.price == b.price ? a.player.id < b.player.id : a.price > b.price
        }
        let player = try XCTUnwrap(quotes.first).player
        let funded = try XCTUnwrap(game.franchiseTagQuote(for: player))
        let teammate = try XCTUnwrap(quotes.dropFirst().first { $0.price + 650 <= funded.price }).player
        XCTAssertGreaterThan(funded.price, 0)
        var early = game
        let prior = early.market!.committed(early.clubs[club])
        try early.useTag(on: player.id)
        XCTAssertEqual(early.market!.committed(early.clubs[club]) - prior, funded.price)
        XCTAssertEqual(early.market?.contracts[player.id]?.guaranteed, funded.price)
        XCTAssertNil(early.franchiseTagQuote(for: player))
        XCTAssertThrowsError(try early.useTag(on: player.id))

        // Filling this roster spot frees its $750k reserve. Price the extension against
        // this season's actual draft slots so a different finish still tests the same boundary.
        // Use an expiring reserve for the one-year deal. A starter can turn down
        // these terms after a strong season before the tag budget is exercised.
        let reserve = try XCTUnwrap(game.clubs[club].players.filter {
            $0.id != player.id && $0.id != teammate.id && game.market?.rights[$0.id] == club
        }.min { $0.grade == $1.grade ? $0.id < $1.id : $0.grade < $1.grade })
        // Filling a roster spot frees its $750k reserve; extending a player whose spot is already counted frees nothing.
        var probe = game
        try probe.offerExtension(reserve.id, deal: Deal(annual: 750, years: 1, guaranteed: 750, shape: .even))
        let freed = try XCTUnwrap(probe.franchiseTagQuote(for: player)).roomAfter - funded.roomAfter + 750
        XCTAssertTrue([0, 750].contains(freed), "\(freed)")
        let boundarySalary = funded.roomAfter + freed
        let salary = boundarySalary + 650
        var boundary = game
        try boundary.offerExtension(reserve.id, deal: Deal(annual: boundarySalary, years: 1,
                                                          guaranteed: boundarySalary, shape: .even))
        try game.offerExtension(reserve.id, deal: Deal(annual: salary, years: 1, guaranteed: salary, shape: .even))
        let short = try XCTUnwrap(game.franchiseTagQuote(for: player))
        XCTAssertEqual(short.price, funded.price)
        XCTAssertEqual(short.roomAfter, -650)
        XCTAssertEqual(short.budget, "$650,000 short")
        XCTAssertThrowsError(try game.useTag(on: player.id))
        XCTAssertEqual(game.market?.rights[player.id], club)
        XCTAssertFalse(game.market!.tagged.contains(club))
        XCTAssertEqual(boundary.franchiseTagQuote(for: player)?.roomAfter, 0)
        XCTAssertNoThrow(try boundary.useTag(on: player.id))

        XCTAssertGreaterThanOrEqual(try XCTUnwrap(game.franchiseTagQuote(for: teammate)).roomAfter, 0)
        try game.useTag(on: teammate.id)
        XCTAssertNil(game.franchiseTagQuote(for: player))
    }

    func testTagExtensionReplacesTenderAndPreservesOneTagLimit() throws {
        var game = Career(seed: 115)
        let id = game.openings[1]
        try game.acceptJob(id)
        game.staffOffice?.secureJob = true
        for _ in 1...22 { try game.advanceWeek() }
        try game.openRetention()
        let player = try XCTUnwrap(game.clubs[id].players.filter { game.market?.rights[$0.id] == id }
            .sorted { $0.grade < $1.grade }.first)
        let tag = game.market!.tagPrice(player, clubs: game.clubs)
        let beforeReview = game.market!.retentionReview(for: game.clubs[id])
        XCTAssertEqual(beforeReview.tagStatus, "Available")
        XCTAssertTrue(beforeReview.players.contains { $0.id == player.id })
        try game.useTag(on: player.id)
        let afterReview = game.market!.retentionReview(for: game.clubs[id])
        XCTAssertEqual(afterReview.tagStatus, "Used on \(player.name)")
        XCTAssertEqual(afterReview.players.map(\.id), beforeReview.players.map(\.id).filter { $0 != player.id })
        let before = game.market!.committed(game.clubs[id])
        let value = game.evaluation(of: player, for: id, extensionMarket: game.market)
        let tender = try XCTUnwrap(game.market?.contracts[player.id])
        let lowerPay = try Deal(annual: tag - 100, years: 1, guaranteed: tag - 100, shape: .even)
        let ordinaryTarget = Double(value.estimate) * 1.02
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: lowerPay, to: player, club: game.clubs[id], value: value), ordinaryTarget)
        XCTAssertThrowsError(try game.offerExtension(player.id, deal: lowerPay))
        try game.negotiateExtension(player.id, deal: lowerPay)
        let counter = try XCTUnwrap(game.agentCounter(for: player.id, extending: true))
        XCTAssertTrue(counter.reason.contains("guaranteed franchise tender"))
        // The agent prices his counter against the tender with his own valuation, not the club's scouted one.
        let agentValue = game.agentEvaluation(of: player, for: id, extensionMarket: game.market)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: counter.terms, to: player, club: game.clubs[id], value: agentValue),
                                    Evaluation.appeal(of: tender, to: player, club: game.clubs[id], value: agentValue))
        XCTAssertEqual(game.market?.contracts[player.id], tender)
        XCTAssertEqual(game.market?.committed(game.clubs[id]), before)
        XCTAssertEqual(game.market?.taggedPlayers?[id], player.id)

        let tenderAppeal = Evaluation.appeal(of: tender, to: player, club: game.clubs[id], value: value)
        let multiyear = try XCTUnwrap(Evaluation.leastExpensiveTerms(upTo: tag - 1, terms: { annual in
            try! Deal(annual: annual, years: 3, guaranteed: annual * 3, shape: .even)
        }, accepted: {
            Evaluation.appeal(of: $0, to: player, club: game.clubs[id], value: value) >= max(ordinaryTarget, tenderAppeal)
        }))
        var longerContract = game
        try longerContract.offerExtension(player.id, deal: multiyear)
        XCTAssertEqual(longerContract.market?.contracts[player.id], multiyear)
        XCTAssertLessThan(multiyear.originalAnnual, tag)
        XCTAssertGreaterThan(multiyear.guaranteed, tag)
        XCTAssertTrue(longerContract.market!.tagged.contains(id))

        let salary = max(tag + 100, value.estimate * 2)
        let extensionDeal = try Deal(annual: salary, years: 1, guaranteed: salary, shape: .even)
        let outlook = try game.contractOutlook(for: player, club: id, deal: extensionDeal, extending: true)
        XCTAssertEqual(outlook.seasons.first?.year, game.personnelYear)
        var withoutTender = try XCTUnwrap(game.market)
        withoutTender.contracts[player.id] = nil
        XCTAssertEqual(outlook.seasons.first?.room, game.signingRoom(withoutTender, club: game.clubs[id], signing: player.position) - salary)
        XCTAssertEqual(game.market?.contracts[player.id]?.current, tag)
        try game.offerExtension(player.id, deal: extensionDeal)
        XCTAssertEqual(game.market?.contracts[player.id], extensionDeal)
        XCTAssertNil(game.market?.extensions[player.id])
        XCTAssertEqual(game.market!.committed(game.clubs[id]), before - tag + salary)
        XCTAssertTrue(game.market!.tagged.contains(id))
        XCTAssertEqual(game.market!.retentionReview(for: game.clubs[id]).tagStatus, "Used")
        XCTAssertFalse(game.market!.canExtend(player.id))
        XCTAssertThrowsError(try game.offerExtension(player.id, deal: extensionDeal))
        let underContract = try XCTUnwrap(game.clubs[id].players.first { p in
            p.id != player.id && game.market?.contracts[p.id]?.years == 1 && game.market?.rights[p.id] == nil
        })
        XCTAssertTrue(game.market!.canExtend(underContract.id))
    }

    func testInvalidWeekLeavesCareerUnchanged() throws {
        var game = Career(seed: 783)
        try game.acceptJob(game.openings[1])
        let last = try XCTUnwrap(game.schedule.last(where: { $0.week == 1 }))
        game.clubs[last.away].players = []
        let before = game
        XCTAssertThrowsError(try game.advanceWeek())
        XCTAssertEqual(game, before)
    }

    func testMultiweekAdvanceSavesEachBoundaryAndIdentifiesDeadline() throws {
        var game = Career(seed: 783)
        try game.acceptJob(game.openings[1])
        var prefs = AdvancePreferences()
        prefs.starterInjury = false
        prefs.tradeCalls = false
        game.advancePreferences = prefs
        var boundaries: [Int] = []
        try game.advance(to: 23, checkpoint: { boundaries.append($0.week) })
        XCTAssertEqual(boundaries, Array(2...9))
        XCTAssertTrue(game.calendarNotice?.contains("deadline") == true)
        XCTAssertEqual(game.calendarEvents?.first?.subject, .deadline)
        XCTAssertEqual(game.calendarEvents?.first?.detail, game.tradeDeadlineNotice)
        XCTAssertTrue(game.tradeWindowOpen)
        // After the deadline the calendar stops only for playoff news: a settled race on the way (#514), then the field.
        while game.week < 19 {
            try game.advance(to: 23)
            XCTAssertEqual(game.calendarEvents?.first?.subject, .playoffs)
        }
        XCTAssertEqual(game.week, 19)
        XCTAssertEqual(game.calendarEvents?.first?.subject, .playoffs)
        XCTAssertNil(game.tradeDeadlineNotice)
        XCTAssertFalse(game.tradeWindowOpen)
    }

    func testExistingCallDoesNotStopTwiceAndScoutingNamesAnUnresolvedProspect() throws {
        var game = Career(seed: 393)
        let user = game.openings[1]
        try game.acceptJob(user)
        var prefs = AdvancePreferences()
        prefs.starterInjury = false
        prefs.scoutingUpdates = true
        game.advancePreferences = prefs
        let prospect = try XCTUnwrap(game.draft?.board.first)
        game.pinProspect(prospect.id)
        let scheme = PlayerRole.preferred(at: prospect.athlete.position, in: game.clubs[user].plan)
        let alternate = try XCTUnwrap(PlayerRole.options(at: prospect.athlete.position).first { $0.name != scheme.name })
        try game.setBoardRole(alternate.name, for: prospect.id)
        let caller = (user + 1) % 32
        game.tradeInbox = [TradeProposal(id: 17, buyer: caller, seller: user, offered: TradeAssets(players: [game.clubs[caller].players[0].id]),
                                         wanted: TradeAssets(players: [game.clubs[user].players[0].id]), year: game.year, week: 1)]
        try game.advance(to: 9)
        XCTAssertEqual(game.week, 2)
        XCTAssertEqual(game.calendarEvents?.map(\.subject), [.scouting])
        XCTAssertEqual(game.calendarEvents?.first?.playerID, prospect.id)
        XCTAssertTrue(game.calendarEvents?.first?.detail.contains(alternate.name) == true)
        for method in ScoutMethod.allCases { try game.scout(prospect.id, method: method) }
        try game.advance(to: 4)
        XCTAssertFalse(game.calendarEvents?.contains { $0.subject == .scouting } == true)
    }
}
