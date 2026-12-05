import XCTest
@testable import PersonnelCore

final class TradeStaffTests: XCTestCase {
    func testSecondReadWindowsMatterToBothClubsWithTheSameBoxScore() throws {
        let club = Career(seed: 815).clubs[0]
        let wideout = try XCTUnwrap(club.depth(at: .wr).first)
        let corner = try XCTUnwrap(club.depth(at: .cb).first)
        func line(_ openings: Int, for defender: Bool, targets: Int = 30) -> PlayerLine {
            let work = SecondRouteWork(reads: 110, openings: openings, targets: targets, catches: targets / 2, expectedOpenHundredths: 5700)
            var duties = ProAssignments(), film = FilmCounts(), line = PlayerLine()
            if defender { duties.secondCoverage = work }
            else {
                duties.secondRoutes = work
                line.targets = targets
                line.catches = targets / 2
                line.receivingYards = targets * 7
                film.catchableTargets = targets * 2 / 3
            }
            film.assignments = duties
            line.film = film
            line.snaps = 320
            return line
        }
        func price(_ player: Athlete, _ line: PlayerLine) -> Valuation {
            Evaluation.value(player, to: club, line: line, cap: 255_000)
        }
        for targets in [0, 30] {
            XCTAssertGreaterThan(price(wideout, line(80, for: false, targets: targets)).estimate,
                                 price(wideout, line(30, for: false, targets: targets)).estimate)
        }
        XCTAssertGreaterThan(price(corner, line(30, for: true)).estimate, price(corner, line(80, for: true)).estimate)
        XCTAssertGreaterThan(CampDepth.positionFilm(line(80, for: false)), CampDepth.positionFilm(line(30, for: false)))
        XCTAssertGreaterThan(CampDepth.positionFilm(line(30, for: true)), CampDepth.positionFilm(line(80, for: true)))
    }

    func testCheckdownFilmPricesTheDefenderWhoHadTheAssignment() throws {
        let club = Career(seed: 815).clubs[0]
        let player = try XCTUnwrap(club.depth(at: .s).first)
        func tape(openings: Int, targets: Int) -> PlayerLine {
            var line = PlayerLine(), film = FilmCounts(), work = ProAssignments()
            work.checkdowns = CheckdownWork(targets: targets, openings: openings, catches: openings, picks: 0,
                                           expectedOpenHundredths: 72 * targets)
            film.assignments = work; line.film = film; line.snaps = 300
            return line
        }
        let strong = tape(openings: 37, targets: 85), weak = tape(openings: 78, targets: 85)
        let value = Evaluation.value(player, to: club, line: strong, cap: 255_000)
        XCTAssertTrue(value.evidence.contains("37 catches on 85 throws"))
        XCTAssertGreaterThan(value.estimate, Evaluation.value(player, to: club, line: weak, cap: 255_000).estimate)
        XCTAssertGreaterThan(CampDepth.positionFilm(strong), CampDepth.positionFilm(weak))
        XCTAssertGreaterThan(value.projectedGrade, Evaluation.value(player, to: club, line: tape(openings: 0, targets: 1), cap: 255_000).projectedGrade)
        var measured = FilmCounts(), historical = FilmCounts(), assignments = ProAssignments()
        measured.coverageReads = 30; historical.coverageReads = 20
        assignments.coverageReference = CoverageReference(reads: 30, expectedHundredths: 1_700)
        measured.assignments = assignments
        historical.merge(measured)
        XCTAssertEqual(historical.expectedOpenWindows(legacyRate: 0.44), 25.8, accuracy: 0.001)
    }
    func testProtectionStaffPricesChipsIndependentlyOfReceivingTotals() throws {
        let game = Career(seed: 918)
        var protective = game.clubs[0], quick = protective
        protective.plan.extraProtection = 0.80
        quick.plan.extraProtection = 0.10
        let end = try XCTUnwrap(protective.depth(at: .te).first)
        func tape(contacts: Int) -> PlayerLine {
            var line = PlayerLine(), film = FilmCounts(), duties = ProAssignments()
            line.snaps = 500; line.targets = 22; line.catches = 13; line.receivingYards = 160
            duties.pickups = PickupWork(sets: 80, contacts: contacts, releases: 6, expectedHundredths: 6_000)
            film.assignments = duties; line.film = film
            return line
        }
        let clean = tape(contacts: 72), missed = tape(contacts: 40)
        func premium(_ club: GameClub) -> Int {
            Evaluation.value(end, to: club, line: clean, cap: 255_000).estimate -
                Evaluation.value(end, to: club, line: missed, cap: 255_000).estimate
        }
        XCTAssertGreaterThan(premium(protective), premium(quick))
        XCTAssertGreaterThan(premium(quick), 0)
        XCTAssertGreaterThan(CampDepth.positionFilm(clean), CampDepth.positionFilm(missed))
        XCTAssertTrue(Evaluation.value(end, to: protective, line: clean, cap: 255_000).evidence.contains("72 successful chips"))
        XCTAssertTrue(Evaluation.value(end, to: protective, line: clean, cap: 255_000).evidence.contains("13 catches"))
    }
    func testPickRightsChangeHandsAndCannotBeSpentTwice() throws {
        var game = Career(seed: 144)
        let user = game.openings[0]
        try game.acceptJob(user)
        let other = (user + 1) % 32
        let rights = game.availablePicks(user)
        let give = try XCTUnwrap(rights.first(where: { $0.round == 1 }))
        let get = try XCTUnwrap(game.availablePicks(other).first(where: { $0.round == 5 }))
        let deal = TradeProposal(id: 1, buyer: user, seller: other, offered: TradeAssets(picks: [give.id]),
                                 wanted: TradeAssets(picks: [get.id]), year: game.year, week: 1)
        XCTAssertTrue(try game.assess(deal).acceptable)
        try game.submitTrade(deal)
        XCTAssertTrue(game.availablePicks(user).contains { $0.id == get.id })
        let notes = try XCTUnwrap(game.clubReport(other).first { $0.title == "Recent moves" })
        XCTAssertTrue(notes.lines.first?.contains("\(give.year) R1") == true)
        XCTAssertTrue(notes.lines.first?.contains("\(get.year) R5") == true)
        XCTAssertThrowsError(try game.submitTrade(deal))
        game.week = 10
        XCTAssertThrowsError(try game.assess(deal))
    }

    func testLivePickPricePaysForActualDistanceAndKeepsBlindFutureRightsProjected() throws {
        var game = Career(seed: 571)
        let user = game.openings[0], other = (user + 1) % 32
        try game.acceptJob(user)
        let year = game.year + 1
        var order = (0..<224).map { PickRight(year: year, round: 1 + $0 / 32, original: $0 % 32, owner: other) }
        order[65].owner = user
        let future = PickRight(year: year + 1, round: 4, original: other, owner: other)
        game.pickRights = order + [future]
        game.draft?.order = order
        game.draft?.cursor = 65
        game.market?.phase = .draft
        func price(_ slot: Int) -> Double { game.livePickPrice(order[slot-1]) }
        XCTAssertGreaterThan(price(66), price(82))
        XCTAssertEqual(price(114) / (price(66) - price(82)), 0.96, accuracy: 0.01)
        XCTAssertGreaterThan(game.expectedPickValue(order[113]) / (game.expectedPickValue(order[65]) - game.expectedPickValue(order[81])), 2.7)
        XCTAssertEqual(price(16), 29_000, accuracy: 1)
        XCTAssertNil(game.knownDraftSlot(future))
        XCTAssertGreaterThan(game.livePickPrice(future), 0)
        var quote = TradeProposal(id: 1, buyer: user, seller: other, offered: TradeAssets(picks: [order[65].id]),
                                  wanted: TradeAssets(picks: [order[81].id, order[113].id]), year: game.year, week: game.week)
        XCTAssertTrue(try game.assess(quote).acceptable)
        let pure = try game.assess(quote)
        let added = try XCTUnwrap(game.clubs[user].players.first { athlete in
            guard let value = try? game.tradeValue(TradeAssets(players: [athlete.id]), from: user, for: other),
                  value > 0 else { return false }
            var package = quote
            package.offered.players = [athlete.id]
            return (try? game.assess(package))?.feasible == true
        })
        quote.offered.players = [added.id]
        let mixed = try game.assess(quote)
        XCTAssertTrue(mixed.acceptable)
        XCTAssertLessThan(mixed.difference, pure.difference)
        quote.offered.players = []
        quote.wanted.picks[1] = order[107].id
        XCTAssertFalse(try game.assess(quote).acceptable)
        quote.wanted.picks[1] = order[113].id
        game.market?.phase = .freeAgency
        XCTAssertFalse(try game.assess(quote).acceptable)
    }

    func testKnownPickSwapUsesExactSlotsAndTransfersTheRookieReserve() throws {
        var game = Career(seed: 571)
        let user = game.openings[0], rival = (user + 1) % 32
        try game.acceptJob(user)
        let year = game.year + 1
        var order = (0..<224).map { PickRight(year: year, round: 1 + $0 / 32, original: $0 % 32, owner: rival) }
        order[47].owner = user
        game.pickRights = order
        game.draft?.order = order
        game.draft?.cursor = 47
        game.market?.phase = .draft
        let earlier = order[47], later = order[48]
        XCTAssertGreaterThan(game.expectedPickValue(earlier), game.expectedPickValue(later))
        XCTAssertGreaterThan(game.expectedPickValue(order[31]), game.expectedPickValue(order[32]))
        XCTAssertEqual(game.pickLabel(later), "\(year) R2 · #49")
        XCTAssertNil(game.knownDraftSlot(PickRight(year: year + 1, round: 2, original: later.original, owner: rival)))
        let swap = TradeProposal(id: 0, buyer: user, seller: rival,
                                 offered: TradeAssets(picks: [earlier.id]), wanted: TradeAssets(picks: [later.id]),
                                 year: game.year, week: game.week)
        XCTAssertTrue(try game.assess(swap).acceptable)
        XCTAssertEqual(game.tradeImpact(swap, for: user), ["Next turn #49 · 1 pick before you", "\(year) unsigned rookie salaries · $1.53M → $1.50M"])
        var reverse = swap
        reverse.buyer = rival
        reverse.seller = user
        reverse.offered = swap.wanted
        reverse.wanted = swap.offered
        XCTAssertFalse(try game.assess(reverse).acceptable)
        try game.submitTrade(swap)
        XCTAssertEqual(game.draft?.cursor, 48)
        XCTAssertEqual(game.draft?.selected.last?.teamID, rival)
        XCTAssertEqual(game.draft?.remainingPicks(for: user).map(\.slot), [49])
    }

    func testOnClockTradeShortlistUsesOnlyOurUnpickedPinsInPublishedBoardOrder() throws {
        var game = Career(seed: 33_196)
        let user = game.openings[0], rival = (user + 1) % 32
        try game.acceptJob(user)
        var draft = try XCTUnwrap(game.draft)
        draft.order = [PickRight(year: game.year + 1, round: 1, original: user, owner: user)]
        XCTAssertTrue(draft.availableTradePins(for: user).isEmpty)
        for i in 0..<4 { draft.board[i].pinned = true }
        draft.board[0].teamID = rival
        draft.board[1].publicRank = nil
        draft.board[2].publicRank = 36
        draft.board[3].publicRank = 16
        XCTAssertEqual(draft.availableTradePins(for: user).map(\.id), [draft.board[3].id, draft.board[2].id, draft.board[1].id])
        XCTAssertTrue(draft.availableTradePins(for: rival).isEmpty)
        draft.cursor = 1
        XCTAssertTrue(draft.availableTradePins(for: user).isEmpty)
    }

    func testConsecutiveTradeBacksRespectRetainedPicksAndReportOnlyNewlyTakenPins() throws {
        var game = Career(seed: 64_128)
        let user = game.openings[0], rival = (user + 1) % 32, other = (user + 2) % 32
        try game.acceptJob(user)
        let year = game.year + 1
        let order = [user, user, rival, other, rival, other].enumerated().map { index, owner in
            PickRight(year: year, round: 1, original: index, owner: owner)
        }
        let future = PickRight(year: year + 1, round: 7, original: rival, owner: rival)
        let season = game.year, week = game.week
        func swap(_ sending: [PickRight], _ receiving: PickRight) -> TradeProposal {
            TradeProposal(id: 0, buyer: user, seller: rival, offered: TradeAssets(picks: sending.map(\.id)),
                          wanted: TradeAssets(picks: [receiving.id]), year: season, week: week)
        }
        game.pickRights = order + [future]
        var board = try XCTUnwrap(game.draft)
        board.order = order
        for i in board.board.indices { board.board[i].pinned = true }
        game.draft = board
        game.market?.phase = .draft
        let first = swap([order[0]], order[2])
        XCTAssertEqual(game.draftWaitAfterTrade(first, for: user), "Next turn #2 · 1 pick before you")
        try game.submitTrade(first)
        XCTAssertEqual(game.draft?.pinsTakenAfterTrade(for: user).compactMap(\.draftSlot), [1])
        var chosePlayer = game
        let target = try XCTUnwrap(chosePlayer.draft?.board.first { $0.teamID == nil })
        try chosePlayer.chooseProspect(target.id)
        XCTAssertNil(chosePlayer.draft?.tradedPinNotice(for: user))

        let second = swap([order[1], order[2]], order[4])
        XCTAssertEqual(game.draftWaitAfterTrade(second, for: user), "Next turn #5 · 3 picks before you")
        try game.submitTrade(second)
        XCTAssertEqual(game.draft?.pinsTakenAfterTrade(for: user).compactMap(\.draftSlot), [2, 3, 4])
        let exit = swap([order[4]], future)
        XCTAssertEqual(game.draftWaitAfterTrade(exit, for: user), "No picks remaining in this draft")
        try game.submitTrade(exit)
        XCTAssertEqual(game.market?.phase, .camp)
        XCTAssertEqual(game.draft?.pinsTakenAfterTrade(for: user).compactMap(\.draftSlot), [5, 6])
        XCTAssertEqual(game.draft?.selected.filter(\.pinned).count, 6)
    }

    func testCoachSetsSchemeAndDepthOrderSurvivesHire() throws {
        var game = Career(seed: 3)
        let id = game.openings[1]
        try game.acceptJob(id)
        let order = game.clubs[id].players.map(\.id)
        let before = game.staffMember(.defense, club: id)!
        let newDC = try XCTUnwrap(game.staffOffice!.candidates.first { $0.role == .defense && $0.defense != before.defense })
        try game.hire(newDC.id, for: .defense)
        XCTAssertEqual(game.clubs[id].plan.defense, newDC.defense)
        XCTAssertEqual(game.clubs[id].players.map(\.id), order)
    }

    func testWeeklyStaffPlanRespondsToTheOpponentAndPreservesTheGMChart() throws {
        var game = Career(seed: 503)
        let club = 0, rival = 1
        let tackle = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.position == .ot })
        let edge = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.position == .edge })
        game.clubs[club].players[tackle].skills.technique = 48
        game.clubs[rival].players[edge].skills.technique = 89
        game.clubs[club].plan.offense = .protected
        game.clubs[club].plan.extraProtection = 0.55
        let active = game.clubs[club].players.map(\.id)
        let protect = game.weeklyPlan(for: club, against: rival)
        XCTAssertGreaterThan(protect.team.plan.extraProtection ?? 0, 0.55)
        game.clubs[club].plan.offense = .quick
        let release = game.weeklyPlan(for: club, against: rival)
        XCTAssertLessThan(release.team.plan.verticalReadAdjustment ?? 0, 0)
        XCTAssertEqual(release.team.players.map(\.id), active)
        XCTAssertEqual(game.clubs[club].plan.extraProtection, 0.55)
    }

    func testScoutsCanPriceIdenticalYardageDifferently() throws {
        let game = Career(seed: 7)
        let club = game.clubs[0]
        let p = try XCTUnwrap(club.depth(at: .wr).first)
        var low = PlayerLine()
        low.snaps = 700; low.targets = 90; low.catches = 50; low.receivingYards = 650
        var lowFilm = FilmCounts()
        lowFilm.firstReads = 120; lowFilm.wonWindow = 36; lowFilm.catchableTargets = 75; lowFilm.drops = 14
        low.film = lowFilm
        var context = low
        context.film?.wonWindow = 86; context.film?.catchableTargets = 54; context.film?.drops = 3
        let a = Evaluation.value(p, to: club, line: low, cap: 255_000)
        let b = Evaluation.value(p, to: club, line: context, cap: 255_000)
        XCTAssertGreaterThan(b.estimate, a.estimate)
    }

    func testCoachUsesAnEarlierReadAgainstInteriorPressureAndValuesInteriorWork() throws {
        var career = Career(seed: 503)
        let neutral = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 70)
        for team in 0...1 {
            for index in career.clubs[team].players.indices {
                career.clubs[team].players[index].skills = neutral
            }
        }
        let team = 0, rival = 1
        let star = try XCTUnwrap(career.clubs[rival].players.firstIndex { $0.position == .dt })
        let starID = career.clubs[rival].players[star].id
        career.clubs[rival].players[star].skills.technique = 97
        career.clubs[rival].players[star].skills.power = 96
        career.clubs[team].plan.offense = .protected
        career.clubs[team].plan.extraProtection = 0.60
        let plan = career.weeklyPlan(for: team, against: rival)
        XCTAssertEqual(plan.protectionMatchup?.lane, .interior)
        XCTAssertEqual(plan.protectionMatchup?.rusher.id, starID)
        XCTAssertLessThan(plan.team.plan.verticalReadAdjustment ?? 0, 0)
        XCTAssertEqual(plan.team.plan.extraProtection, 0.60)
        career.clubs[rival].players[star].weeksOut = 2
        XCTAssertNotEqual(career.weeklyPlan(for: team, against: rival).protectionMatchup?.rusher.id, starID)

        let player = career.clubs[rival].players[star]
        var rushing: PressureReference?, blocking: PressureReference?
        for index in 0..<120 {
            let hit = index < 23
            rushing = PressureReference(deep: false, helped: false, manPressure: false, pressured: hit, lane: .interior).combined(with: rushing)
            blocking = PressureReference(deep: true, helped: false, manPressure: false, pressured: hit, lane: .interior).combined(with: blocking)
        }
        var line = PlayerLine(), film = FilmCounts()
        line.snaps = 800
        line.pressures = 23
        line.defensiveSacks = 7
        film.rushOpportunities = 120
        film.rushingReference = rushing
        line.film = film
        let quick = Evaluation.value(player, to: career.clubs[team], line: line, cap: 255_000)
        line.film?.rushingReference = blocking
        let deep = Evaluation.value(player, to: career.clubs[team], line: line, cap: 255_000)
        XCTAssertGreaterThan(quick.estimate, deep.estimate)
        XCTAssertTrue(quick.evidence.contains("23 pressures on 120 charted rushes · 21.6 expected · 7 sacks"))
    }

    func testSamePressureTotalCarriesDifferentValueDependingOnTheJob() throws {
        let club = Career(seed: 1773).clubs[0]
        func season(deep: Bool, blocking: Bool) -> PlayerLine {
            var sample: PressureReference?
            for i in 0..<120 {
                let play = PressureReference(deep: deep, helped: !deep, manPressure: false, pressured: i < 24)
                sample = play.combined(with: sample)
            }
            var line = PlayerLine()
            var chart = FilmCounts()
            line.snaps = 612
            if blocking {
                chart.passBlocks = 120
                chart.pressuresAllowed = 24
                chart.blockingReference = sample
            } else {
                line.pressures = 24
                chart.rushOpportunities = 120
                chart.rushingReference = sample
            }
            line.film = chart
            return line
        }
        for position in [Position.ot,.edge] {
            let player = try XCTUnwrap(club.depth(at: position).first)
            let quick = season(deep: false, blocking: position == .ot), long = season(deep: true, blocking: position == .ot)
            let difficult = position == .ot ? long : quick, easy = position == .ot ? quick : long
            let higher = Evaluation.value(player, to: club, line: difficult, cap: 255_000)
            let lower = Evaluation.value(player, to: club, line: easy, cap: 255_000)
            XCTAssertGreaterThan(higher.estimate, lower.estimate)
            XCTAssertGreaterThan(CampDepth.positionFilm(difficult), CampDepth.positionFilm(easy))
            XCTAssertTrue(higher.evidence.contains("24 pressures"))
            XCTAssertTrue(higher.evidence.contains("120 charted"))
            XCTAssertTrue(higher.evidence.contains("expected"))
        }
        var old = PlayerLine(), chart = FilmCounts()
        chart.passBlocks = 50
        chart.pressuresAllowed = 10
        old.film = chart
        old.add(season(deep: true, blocking: true))
        let mixed = try XCTUnwrap(old.film)
        XCTAssertEqual(mixed.passBlocks, 170)
        XCTAssertEqual(mixed.blockingReference?.sets, 120)
        XCTAssertEqual(mixed.blockingReference.expectedPressures(total: 170, legacyRate: 0.20), 59.2, accuracy: 0.01)
    }

    func testRivalCanFundAShortDealWhenThePreferredLongerGuaranteeWillNotFit() throws {
        let career = Career(seed: 571), club = career.clubs[0]
        let market = try XCTUnwrap(career.market)
        var player = try XCTUnwrap(club.players.first { PlayerPreferences($0).security >= 0.52 })
        player.age = 31
        let value = Valuation(estimate: 15_000, projectedGrade: 85, expectedRole: 0.95, fit: "", evidence: "")
        let opening = try Deal(annual: 1_000, years: 3, guaranteed: 1_500, shape: .even)
        let room = [15_000, 750, 750, 750]
        let offer = RivalMarketSearch.startingOffer(opening, player: player, club: club, gradeOfIncumbent: 67,
                                                   value: value, agent: value, funding: room, market: market)
        let target = market.acceptanceTarget(for: value)
        XCTAssertEqual(offer.deal.years, 1)
        XCTAssertEqual(offer.deal.guaranteed, offer.deal.salaries[0])
        XCTAssertLessThan(offer.deal.originalAnnual, room[0])
        XCTAssertTrue(offer.deal.fits(room: room))
        XCTAssertTrue(offer.note?.contains("guaranteed season") == true)
        XCTAssertGreaterThan(offer.priority, 0)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: offer.deal, to: player, club: club, value: value), target)
        let cheaper = offer.deal.originalAnnual - 50
        let below = try Deal(annual: cheaper, years: 1, guaranteed: cheaper, shape: .even)
        XCTAssertLessThan(Evaluation.appeal(of: below, to: player, club: club, value: value), target)
        let competitive = RivalMarketSearch.startingOffer(offer.deal, player: player, club: club, gradeOfIncumbent: 67,
                                                         value: value, agent: value, funding: room, market: market)
        XCTAssertEqual(competitive.deal, offer.deal)
        XCTAssertNil(competitive.note)
        let depth = RivalMarketSearch.startingOffer(opening, player: player, club: club, gradeOfIncumbent: 86,
                                                   value: value, agent: value, funding: room, market: market)
        XCTAssertEqual(depth.deal, opening)
        XCTAssertEqual(depth.priority, 0)
    }

    func testRivalCoordinatorGetsHeadJobAndBothClubsKeepACompleteStaff() throws {
        var game = Career(seed: 200)
        let club = game.openings[0]
        try game.acceptJob(club)
        let rival = (club + 1) % 32
        let coach = try XCTUnwrap(game.staffMember(.offense, club: rival))
        let mentor = try XCTUnwrap(game.staffMember(.head, club: rival)).name
        XCTAssertThrowsError(try game.appointHeadCoach(coach.id, from: rival))
        game.market?.phase = .retention
        game.staffOffice?.budgets[club] = 40_000
        try game.appointHeadCoach(coach.id, from: rival)
        XCTAssertEqual(game.staffMember(.head, club: club)?.mentor, mentor)
        XCTAssertEqual(game.staffMember(.head, club: club)?.id, coach.id)
        XCTAssertNotEqual(game.staffMember(.offense, club: rival)?.id, coach.id)
        let office = try XCTUnwrap(game.staffOffice)
        let ids = (office.staffs.flatMap { $0 } + office.candidates).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(office.appointments?.contains { $0.person == coach.id && $0.previousClub == rival && $0.club == club } == true)
    }
}
