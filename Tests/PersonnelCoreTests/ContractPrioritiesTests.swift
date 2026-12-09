import XCTest
@testable import PersonnelCore

/// #272: visible contract priorities, the re-sign read, and camp holdouts.
final class ContractPrioritiesTests: XCTestCase {
    private func camp(seed: UInt64 = 387) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        game.week = 23
        game.history = [SeasonFinish(year: game.year, champion: 1, runnerUp: 2, standings: Standings.table(game.schedule))]
        try game.completeCampRoster(for: club)
        return (game, club)
    }

    private func situation(_ priorities: ContractPriorities, standing: Double, loyalty: Double = 0) -> ContractSituation {
        ContractSituation(winning: priorities.winning, loyalty: loyalty, standing: standing, weight: 1.15 - 0.5 * priorities.money)
    }

    func testEveryPlayerShowsFiveStablePriorityLevels() {
        let game = Career(seed: 64511)
        let players = game.clubs.flatMap(\.players)
        var seen = Set<PriorityLevel>()
        for p in players {
            let priorities = game.contractPriorities(of: p)
            XCTAssertEqual(priorities.levels.map(\.name), ["Money", "Security", "Winning", "Role", "Loyalty"])
            XCTAssertEqual(priorities, game.contractPriorities(of: p))
            for weight in [priorities.money, priorities.security, priorities.winning, priorities.role, priorities.loyalty] {
                XCTAssertTrue((0...1).contains(weight))
            }
            XCTAssertFalse(priorities.summary.contains("\u{2014}"))
            priorities.levels.forEach { seen.insert($0.level) }
        }
        XCTAssertEqual(seen, Set(PriorityLevel.allCases), "The league spans every level")
    }

    func testAVeteranWithoutATitleCaresMoreAboutWinningAndTenureBuildsLoyalty() {
        XCTAssertGreaterThan(ContractTemperament.winning(base: 0.4, age: 33, titles: 0), ContractTemperament.winning(base: 0.4, age: 25, titles: 0))
        XCTAssertLessThan(ContractTemperament.winning(base: 0.4, age: 33, titles: 1), ContractTemperament.winning(base: 0.4, age: 33, titles: 0))
        XCTAssertGreaterThan(ContractTemperament.loyalty(base: 0.3, seasonsWithClub: 4), ContractTemperament.loyalty(base: 0.3, seasonsWithClub: 0))
    }

    /// Matched offers: the same player chooses between more money at a losing club and a little less at a contender.
    /// His stated Winning priority predicts the choice.
    func testStatedWinningPriorityPredictsTheChosenOffer() throws {
        let game = Career(seed: 64511)
        let club = game.clubs[0]
        let contender = try Deal(annual: 8_000, years: 3, guaranteed: 12_000, shape: .even)
        let richer = try Deal(annual: 8_350, years: 3, guaranteed: 12_525, shape: .even)
        var picks: [PriorityLevel: (contender: Int, total: Int)] = [:]
        for p in game.clubs.flatMap(\.players) where ![.wr, .te].contains(p.position) {
            let priorities = game.contractPriorities(of: p)
            var winner = Valuation(estimate: 8_000, projectedGrade: 75, expectedRole: 0.8, fit: "", evidence: "")
            var loser = winner
            winner.situation = situation(priorities, standing: 0.85)
            loser.situation = situation(priorities, standing: 0.25)
            let chooseContender = Evaluation.appeal(of: contender, to: p, club: club, value: winner)
                > Evaluation.appeal(of: richer, to: p, club: club, value: loser)
            let level = PriorityLevel(priorities.winning)
            picks[level, default: (0, 0)].total += 1
            if chooseContender { picks[level, default: (0, 0)].contender += 1 }
        }
        func rate(_ level: PriorityLevel) -> Double {
            let row = picks[level] ?? (0, 0)
            return Double(row.contender) / Double(max(1, row.total))
        }
        XCTAssertGreaterThan(picks[.low]?.total ?? 0, 30)
        XCTAssertGreaterThan(picks[.high]?.total ?? 0, 30)
        XCTAssertLessThan(rate(.low), 0.25)
        XCTAssertGreaterThan(rate(.high), 0.75)
    }

    func testLoyaltyCountsOnlyAtHisOwnClubAndFadesWhenHeIsUnderpaid() throws {
        var game = Career(seed: 64511)
        let p = try XCTUnwrap(game.clubs[3].players.first { $0.position == .lb })
        game.market?.contracts[p.id] = try Deal(annual: 6_000, years: 2, guaranteed: 0, shape: .even)
        let home = game.contractSituation(of: p, club: 3, estimate: 6_000)
        XCTAssertGreaterThan(home.loyalty, 0)
        XCTAssertEqual(game.contractSituation(of: p, club: 4, estimate: 6_000).loyalty, 0)
        XCTAssertLessThan(game.contractSituation(of: p, club: 3, estimate: 15_000).loyalty, home.loyalty)
        let deal = try Deal(annual: 6_000, years: 2, guaranteed: 6_000, shape: .even)
        var value = Valuation(estimate: 6_000, projectedGrade: 75, expectedRole: 0.8, fit: "", evidence: "")
        value.situation = home
        let atHome = Evaluation.appeal(of: deal, to: p, club: game.clubs[3], value: value)
        value.situation = game.contractSituation(of: p, club: 4, estimate: 6_000)
        XCTAssertGreaterThan(atHome, Evaluation.appeal(of: deal, to: p, club: game.clubs[4], value: value))
    }

    func testFiledHistoryKeepsTitlesAndCurrentClubTenure() throws {
        var career = Career(seed: 64511)
        let club = 3
        let player = try XCTUnwrap(career.clubs[club].players.first)
        let standings = Standings.table(career.schedule)
        let seasons = [(2022, club), (2023, 1), (2024, club), (2025, club)]
        career.history = [(2022, 1), (2023, 1), (2024, 1), (2025, club)].map { year, champion in
            SeasonFinish(year: year, champion: champion, runnerUp: 2, standings: standings)
        }
        let rows = seasons.map { year, team in PlayerSeason(year: year, club: team, line: PlayerLine()) }
        career.playerHistory = [player.id: rows]
        let inline = career.contractSituation(of: player, club: club, estimate: 6_000)
        XCTAssertEqual(career.titlesWon(by: player.id), 2)
        XCTAssertEqual(career.straightSeasons(of: player.id, with: club), 2)

        career.historyArchive.active?[player.id] = nil
        career.historyArchive.filed[player.id] = try XCTUnwrap(FiledPlayerSeasons(rows))
        XCTAssertEqual(career.titlesWon(by: player.id), 2)
        XCTAssertEqual(career.straightSeasons(of: player.id, with: club), 2)
        XCTAssertEqual(career.contractSituation(of: player, club: club, estimate: 6_000), inline)
        XCTAssertEqual(career.titlesWon(by: -1), 0)
        XCTAssertEqual(career.straightSeasons(of: -1, with: club), 0)
    }

    func testFiledVeteranHistoryKeepsTheReportAndPreparedDraftPrice() throws {
        var career = Career(seed: 918)
        let club = career.openings[0]
        try career.acceptJob(club)
        career.market?.phase = .draft
        let player = try XCTUnwrap(career.market?.freeAgents.first)
        career.market?.lastSeason[player.id] = nil
        career.statistics[player.id] = nil

        let previousYear = career.year - 5
        var oldLine = PlayerLine()
        oldLine.snaps = 240
        let rows = [PlayerSeason(year: previousYear, club: club, line: oldLine)]
        var attendance = TrainingAttendance(year: career.year - 1)
        attendance.observedWeeks = 3
        attendance.unsignedWeeks[player.id] = 3
        career.market?.lastTrainingSeason = attendance
        career.playerHistory = [player.id: rows]
        let inline = career.evaluation(of: player, for: club)
        XCTAssertTrue(inline.evidence.contains("Most recent game snaps on file came in \(previousYear)."))
        XCTAssertEqual(career.draftVeteranPrices(for: club)(player), inline.estimate)

        career.historyArchive.active?[player.id] = nil
        career.historyArchive.filed[player.id] = try XCTUnwrap(FiledPlayerSeasons(rows))
        XCTAssertEqual(career.evaluation(of: player, for: club), inline)
        XCTAssertEqual(career.draftVeteranPrices(for: club)(player), inline.estimate)
    }

    func testResignReadFollowsResultsRoleAndPay() throws {
        let game = Career(seed: 64511)
        let p = try XCTUnwrap(game.clubs.flatMap(\.players).first {
            let priorities = game.contractPriorities(of: $0)
            return priorities.winning >= 0.5 && priorities.money < 0.5
        })
        let priorities = game.contractPriorities(of: p)
        var happy = Valuation(estimate: 8_000, projectedGrade: 78, expectedRole: 0.95, fit: "", evidence: "")
        happy.situation = situation(priorities, standing: 0.85, loyalty: 0.7)
        let likely = Career.resignRead(player: p, value: happy, currentPay: 7_800)
        XCTAssertEqual(likely.outlook, .likely)
        XCTAssertEqual(likely.agentNote, "His agent says he would take a fair offer to stay.")

        var unhappy = Valuation(estimate: 8_000, projectedGrade: 78, expectedRole: 0.45, fit: "", evidence: "")
        unhappy.situation = situation(priorities, standing: 0.2)
        let unlikely = Career.resignRead(player: p, value: unhappy, currentPay: 2_000)
        XCTAssertEqual(unlikely.outlook, .unlikely)
        XCTAssertTrue(unlikely.reasons.contains("Pay: underpaid for his production"))
        XCTAssertTrue(unlikely.agentNote.hasPrefix("His agent says "))
        XCTAssertLessThanOrEqual(unlikely.reasons.count, 3)
    }

    func testTheReadIsOnlyForTheGMsOwnPlayersWithTalksOpen() throws {
        var game = Career(seed: 64511)
        let user = game.openings[0]
        try game.acceptJob(user)
        let mine = try XCTUnwrap(game.clubs[user].players.first)
        let rival = try XCTUnwrap(game.clubs[(user + 1) % 32].players.first)
        game.market?.contracts[mine.id] = try Deal(annual: 2_000, years: 1, guaranteed: 0, shape: .even)
        game.market?.contracts[rival.id] = try Deal(annual: 2_000, years: 1, guaranteed: 0, shape: .even)
        XCTAssertNotNil(game.resignRead(of: mine, club: user))
        XCTAssertNil(game.resignRead(of: rival, club: (user + 1) % 32))
        game.market?.contracts[mine.id] = try Deal(annual: 2_000, years: 3, guaranteed: 0, shape: .even)
        XCTAssertNotNil(game.resignRead(of: mine, club: user), "Talks are open with years left on the deal (#539)")
        game.market?.extensions[mine.id] = try Deal(annual: 2_000, years: 2, guaranteed: 0, shape: .even)
        XCTAssertNil(game.resignRead(of: mine, club: user), "No read once an extension is agreed")
    }

    /// Starters paid far below their value with two or more years left: only those who put money first hold out,
    /// and only some of them.
    func testOnlyUnderpaidStartersWhoChaseMoneyHoldOut() throws {
        var (game, _) = try camp()
        var m = try XCTUnwrap(game.market)
        for club in game.clubs {
            for p in club.players {
                m.contracts[p.id] = try Deal(annual: 750, years: 3, guaranteed: 0, shape: .even)
                m.extensions[p.id] = nil
                var line = PlayerLine()
                line.snaps = 950
                m.lastSeason[p.id] = line
            }
        }
        game.market = m
        game.openCampHoldouts()
        let holdouts = try XCTUnwrap(game.market?.holdouts)
        XCTAssertEqual(holdouts.year, game.year + 1)
        var eligibleChasers = 0
        for club in game.clubs {
            for p in club.players where ![.k, .p].contains(p.position) {
                let money = game.contractPriorities(of: p).money
                guard holdouts.players[p.id] != nil else {
                    let value = game.agentEvaluation(of: p, for: club.id)
                    if money >= CampHoldout.minimumMoney && value.expectedRole >= 0.8 && value.estimate >= 750 + CampHoldout.minimumGap {
                        eligibleChasers += 1
                    }
                    continue
                }
                XCTAssertGreaterThanOrEqual(PriorityLevel(money), .high, "A holdout shows a High or Very high Money priority")
                let value = game.agentEvaluation(of: p, for: club.id)
                XCTAssertGreaterThanOrEqual(value.expectedRole, 0.8)
                XCTAssertGreaterThanOrEqual(value.estimate - 750, CampHoldout.minimumGap)
                XCTAssertTrue(game.isHoldingOut(p.id))
                XCTAssertEqual(game.holdoutStatus(of: p.id)?.active, true)
            }
        }
        XCTAssertGreaterThan(holdouts.players.count, 0)
        XCTAssertGreaterThan(eligibleChasers, holdouts.players.count, "Most underpaid money-first starters still report")
    }

    private func plantHoldout(_ game: inout Career, club: Int) throws -> Athlete {
        let p = try XCTUnwrap(game.clubs[club].depth(at: .lb).last)
        game.market?.contracts[p.id] = try Deal(annual: 900, years: 3, guaranteed: 0, shape: .even)
        game.market?.extensions[p.id] = nil
        game.market?.holdouts = CampHoldouts(year: game.year + 1,
            players: [p.id: CampHoldout(club: club, salary: 900, ask: 9_000, exhibitionsMissed: 0)])
        return p
    }

    func testTheGMCanReplaceAHoldoutsDealAndHeMissesPreseasonUntilThen() throws {
        var (game, user) = try camp()
        game.market?.newsYear = game.year + 1
        let p = try plantHoldout(&game, club: user)
        XCTAssertTrue(game.isHoldingOut(p.id))
        XCTAssertEqual(game.holdoutStatus(of: p.id)?.active, true)
        XCTAssertNotNil(game.resignRead(of: p, club: user))
        XCTAssertTrue(game.canExtend(p.id))

        try game.playPreseason()
        XCTAssertNil(game.preseasonStatistics?[p.id], "A holdout does not play in the preseason game")
        XCTAssertEqual(game.market?.holdouts?.players[p.id]?.exhibitionsMissed, 1)

        let saved = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertTrue(saved == game)

        let value = game.agentEvaluation(of: p, for: user, extensionMarket: game.market)
        let annual = max(750, value.estimate * 13 / 10 / 50 * 50)
        let deal = try Deal(annual: annual, years: 4, guaranteed: annual * 4, shape: .even)
        XCTAssertTrue(try game.contractOutlook(for: p, club: user, deal: deal, extending: true).fitsCap)
        try game.offerExtension(p.id, deal: deal)
        XCTAssertEqual(game.market?.contracts[p.id], deal, "The new deal replaces the one he held out over")
        XCTAssertNil(game.market?.extensions[p.id])
        XCTAssertFalse(game.isHoldingOut(p.id))
        XCTAssertEqual(game.market?.holdouts?.players[p.id]?.ended, .extended)
        XCTAssertEqual(game.extensionStatus(for: p.id), .closed(.newContractThisYear))
        let headline = try XCTUnwrap(game.leagueFeed.first { $0.kind == .holdout && $0.playerID == p.id })
        XCTAssertEqual(headline.clubID, user)
        XCTAssertEqual(headline.year, game.year + 1)
        XCTAssertTrue(headline.summary.contains("ended his holdout"))
    }

    func testAnUnresolvedHoldoutReportsForTheOpenerAndRivalsStayUnderTheCap() throws {
        var (game, user) = try camp()
        let mine = try plantHoldout(&game, club: user)
        let rivalClub = (user + 5) % 32
        let rival = try XCTUnwrap(game.clubs[rivalClub].depth(at: .wr).first)
        game.market?.contracts[rival.id] = try Deal(annual: 900, years: 3, guaranteed: 0, shape: .even)
        game.market?.holdouts?.players[rival.id] = CampHoldout(club: rivalClub, salary: 900, ask: 9_000, exhibitionsMissed: 0)
        try game.startNextSeason()
        XCTAssertEqual(game.market?.holdouts?.players[mine.id]?.ended, .reported)
        XCTAssertEqual(game.market?.holdouts?.players[mine.id]?.exhibitionsMissed, 3)
        XCTAssertNotNil(game.market?.holdouts?.players[rival.id]?.ended, "A rival extends or waits; either way the holdout ends by the opener")
        XCTAssertEqual(game.holdoutStatus(of: mine.id)?.active, false)
        for club in game.clubs { XCTAssertLessThanOrEqual(game.market!.committed(club), game.market!.cap) }
    }

    /// #563: each preseason game a holdout misses fines him and costs his club his morale, until an extension ends it.
    func testAnIgnoredHoldoutIsFinedAndLosesMoraleUntilHeIsExtended() throws {
        var (game, user) = try camp()
        game.market?.newsYear = game.year + 1
        let p = try plantHoldout(&game, club: user)
        let before = try XCTUnwrap(game.morale(of: p))
        XCTAssertEqual(before.holdout, 0, "Nothing is held against the club before he misses a game")
        XCTAssertTrue(try XCTUnwrap(game.holdoutStatus(of: p.id)).text.contains("fined"))
        let committed = try XCTUnwrap(game.market).committed(game.clubs[user])

        try game.playPreseason()
        XCTAssertEqual(try XCTUnwrap(game.market).committed(game.clubs[user]), committed, "Fines never credit the club's cap")
        let seasons = game.priorSeasons(p.id).count
        let first = CampHoldout.fine(salary: 900, seasons: seasons, exhibition: 1)
        XCTAssertEqual(first, CampHoldout.dailyFine(seasons: seasons) * 14 + (seasons < 4 ? 0 : 50))
        XCTAssertEqual(game.market?.holdouts?.players[p.id]?.fines, first)
        let waiting = try XCTUnwrap(game.morale(of: p))
        XCTAssertEqual(waiting.holdout, -CampHoldout.grievancePerGame, accuracy: 0.0001)
        XCTAssertEqual(waiting.score, max(-1, before.score - CampHoldout.grievancePerGame), accuracy: 0.0001)
        XCTAssertTrue(waiting.reasons.contains("upset his holdout went unanswered"))
        XCTAssertTrue(try XCTUnwrap(game.holdoutStatus(of: p.id)).text.contains("fined \(contractDollars(first))"))

        var ignored = game
        try ignored.startNextSeason()
        let record = try XCTUnwrap(ignored.market?.holdouts?.players[p.id])
        XCTAssertEqual(record.ended, .reported)
        let total = (1...3).map { CampHoldout.fine(salary: 900, seasons: seasons, exhibition: $0) }.reduce(0, +)
        XCTAssertEqual(record.fines, total)
        let after = try XCTUnwrap(ignored.morale(of: p))
        XCTAssertEqual(after.holdout, -3 * CampHoldout.grievancePerGame, accuracy: 0.0001, "The grievance lasts into the season")
        XCTAssertLessThan(after.level, before.level)
        XCTAssertTrue(try XCTUnwrap(ignored.holdoutStatus(of: p.id)).text.contains("fined \(contractDollars(total))"))
        XCTAssertTrue(ignored.leagueFeed.contains { $0.kind == .holdout && $0.playerID == p.id && $0.summary.contains("in fines") })

        let value = game.agentEvaluation(of: p, for: user, extensionMarket: game.market)
        let annual = max(750, value.estimate * 13 / 10 / 50 * 50)
        try game.offerExtension(p.id, deal: try Deal(annual: annual, years: 4, guaranteed: annual * 4, shape: .even))
        XCTAssertEqual(game.market?.holdouts?.players[p.id]?.ended, .extended)
        XCTAssertEqual(try XCTUnwrap(game.morale(of: p)).holdout, 0, "A new deal clears the grievance")
        XCTAssertEqual(game.market?.holdouts?.players[p.id]?.fines, first, "The fines he already paid stay on his record")
    }

    func testAHoldoutSavedBeforeFinesStillLoads() throws {
        struct Old: Codable { let club, salary, ask, exhibitionsMissed: Int }
        let data = try PropertyListEncoder().encode(Old(club: 3, salary: 900, ask: 9_000, exhibitionsMissed: 2))
        let loaded = try PropertyListDecoder().decode(CampHoldout.self, from: data)
        XCTAssertNil(loaded.fines)
        XCTAssertEqual(loaded.grievance, -2 * CampHoldout.grievancePerGame, accuracy: 0.0001)
    }
}
