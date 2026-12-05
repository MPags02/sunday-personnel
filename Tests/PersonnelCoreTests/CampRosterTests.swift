import XCTest
@testable import PersonnelCore

final class CampRosterTests: XCTestCase {
    func testIncumbentCutdownRowShowsHisDatedRegularSeasonWorkload() throws {
        var game = Career(seed: 741)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        let safety = try XCTUnwrap(game.clubs[club].depth(at: .s).last)
        func row(_ game: Career, _ id: Int) throws -> CampPlayer {
            try XCTUnwrap(game.campProjection(for: club).players.first { $0.id == id })
        }
        XCTAssertNil(try row(game, safety.id).previousWork, "No recorded season, no workload line.")
        // At camp the finished regular season lives in the player archive, apart from current exhibition snaps.
        var rookie = PlayerLine()
        rookie.snaps = 472
        rookie.specialSnaps = 201
        game.playerHistory = [safety.id: [PlayerSeason(year: game.year, club: club, line: rookie, position: .s)]]
        var camp = PlayerLine()
        camp.snaps = 9
        camp.specialSnaps = 9
        game.preseasonStatistics = [safety.id: camp]
        let reviewed = try row(game, safety.id)
        XCTAssertEqual(reviewed.previousWork, "\(game.year) regular season · 271 defense · 201 special teams snaps")
        XCTAssertTrue(reviewed.evidence.contains("9 snaps · 9 on special teams"), reviewed.evidence)
        XCTAssertFalse(reviewed.evidence.contains("regular season"), "Camp evidence stays the current exhibition sample.")
        // An older file without a unit split shows only its recorded total, under its own year.
        rookie.specialSnaps = nil
        game.playerHistory = [safety.id: [PlayerSeason(year: game.year - 2, club: club, line: rookie)]]
        XCTAssertEqual(try row(game, safety.id).previousWork, "\(game.year - 2) regular season · 472 snaps")
        game.playerHistory = [safety.id: [PlayerSeason(year: game.year, club: club, line: PlayerLine())]]
        XCTAssertNil(try row(game, safety.id).previousWork, "A season without snaps is not a workload.")

    }

    func testLinemanCutdownWorkloadNamesSnapsBeforeHisPassProtectionCount() throws {
        var game = Career(seed: 741)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        let tackle = try XCTUnwrap(game.clubs[club].depth(at: .ot).last)
        var season = PlayerLine()
        season.snaps = 591; season.specialSnaps = 153; season.linePassSnaps = 252
        game.playerHistory = [tackle.id: [PlayerSeason(year: game.year, club: club, line: season, position: .ot)]]
        let work = try XCTUnwrap(game.campProjection(for: club).players.first { $0.id == tackle.id }?.previousWork)
        XCTAssertEqual(work, "\(game.year) regular season · 438 offense · 153 special teams snaps · 252 recorded in pass protection")
        // The iPhone cutdown UI test finds this row by its dated regular-season prefix.
        XCTAssertNotNil(work.range(of: "^[0-9]{4} regular season · [0-9].*$", options: .regularExpression))
        // Every place that adds the protection count keeps the unit, at every line position, with or without special teams.
        for position in [Position.ot, .og, .c] {
            XCTAssertEqual(season.snapSummary(at: position), "438 offense · 153 special teams snaps · 252 recorded in pass protection")
            XCTAssertTrue(season.headlineWithSnaps(at: position).hasSuffix("438 offense · 153 special teams snaps · 252 recorded in pass protection"))
        }
        season.specialSnaps = nil
        XCTAssertEqual(season.snapSummary(at: .og), "591 snaps · 252 recorded in pass protection")
        season.specialSnaps = 0
        XCTAssertEqual(season.snapSummary(at: .c), "591 snaps · 252 recorded in pass protection")
    }

    func testProposedSigningShowsHisActualSlotAndMostRecentDatedProduction() throws {
        var game = Career(seed: 741)
        let club = game.openings[0]
        try game.acceptJob(club)
        var kicker = try XCTUnwrap(game.clubs[club].depth(at: .k).first)
        game.clubs[club].players.removeAll { $0.position == .k }
        kicker.skills = Skills(power: 48, speed: 48, technique: 48, awareness: 48, hands: 48, stamina: 48)
        game.market?.phase = .camp
        game.market?.contracts[kicker.id] = nil
        game.market?.freeAgents = [kicker]
        func projected(_ career: Career) throws -> CampPlayer {
            try XCTUnwrap(career.campProjection(for: club).players.first { $0.id == kicker.id })
        }
        let blank = try projected(game)
        XCTAssertEqual(blank.positionLabel, "K1")
        XCTAssertEqual(blank.decision, .sign)
        XCTAssertTrue(blank.evidence.contains("No preseason snaps"))
        var past = PlayerLine()
        past.snaps = 115
        past.fieldGoals = 24
        past.fieldGoalAttempts = 27
        game.market?.lastSeason[kicker.id] = past
        let signing = try projected(game)
        XCTAssertTrue(signing.evidence.contains("\(game.year) regular season"))
        XCTAssertTrue(signing.evidence.contains(past.headline(at: .k)))
        XCTAssertNil(signing.previousWork, "A proposed signing's dated production stays in his offer evidence.")
        XCTAssertEqual(signing.projectedRank, 1)
        XCTAssertFalse(game.clubs[club].players.contains { $0.id == kicker.id })
    }

    func testCutdownComparesRealAgentTermsForTheSpecificReserveJob() throws {
        var game = Career(seed: 741)
        let id = game.openings[0]
        try game.acceptJob(id)
        var club = game.clubs[id], ledger = try XCTUnwrap(game.market)
        ledger.phase = .camp
        ledger.round = 6
        game.pickRights = []
        for index in club.players.indices where club.players[index].position == .rb {
            club.players[index].skills = Skills(power: 95, speed: 95, technique: 95, awareness: 95, hands: 95, stamina: 95)
        }
        let old = try XCTUnwrap(ledger.freeAgents.first { $0.position == .rb })
        var veteran = old
        veteran.age = 35
        veteran.skills = Skills(power: 58, speed: 58, technique: 58, awareness: 58, hands: 58, stamina: 58)
        var younger = old
        younger.id += 20_000
        younger.age = 24
        younger.skills = Skills(power: 63, speed: 63, technique: 63, awareness: 63, hands: 63, stamina: 63)
        ledger.freeAgents = [veteran, younger]
        func choose(omitting: Set<Int> = []) throws -> Athlete? {
            let result = try game.campSigning(at: .rb, for: club, ledger: ledger, pool: ledger.freeAgents,
                                              excluding: omitting, budget: 750)
            if let result {
                XCTAssertEqual(result.terms.salaries, [750])
                XCTAssertEqual(result.terms.guaranteed, 187)
                return ledger.freeAgents[result.index]
            }
            return nil
        }
        XCTAssertGreaterThan(Position.rb.starterSalary * (younger.grade - 54) / 55, 750)
        XCTAssertEqual(try choose()?.id, younger.id)
        XCTAssertEqual(try choose(omitting: [younger.id])?.id, veteran.id)
        ledger.freeAgents[1].weeksOut = 2
        XCTAssertEqual(try choose()?.id, veteran.id)
        XCTAssertNil(try choose(omitting: [veteran.id]))
        ledger.freeAgents[1].weeksOut = 0
        // Camp has already lowered every unsigned ask (#9, #10), so the example reserve needs a price above the minimum.
        ledger.freeAgents[1].skills = Skills(power: 78, speed: 78, technique: 78, awareness: 78, hands: 78, stamina: 78)
        XCTAssertNil(try choose(omitting: [veteran.id]), "A healthy reserve can decline the unchanged minimum offer.")
        ledger.freeAgents[1].skills = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        XCTAssertEqual(try choose()?.id, veteran.id, "The highest-rated candidate can decline the funded offer.")
    }

    func testCutdownKeepsAProvenSpecialTeamerAgainstAnEqualYoungerBack() throws {
        var game = Career(seed: 512)
        let id = game.openings[0]
        try game.acceptJob(id)
        let club = game.clubs[id]
        var ledger = try XCTUnwrap(game.market)
        ledger.phase = .camp
        ledger.round = 6
        var veteran = try XCTUnwrap(ledger.freeAgents.first { $0.position == .rb })
        veteran.skills = Skills(power: 55, speed: 55, technique: 55, awareness: 55, hands: 55, stamina: 55)
        veteran.age = 34
        let fit = CampDepth.score(veteran, club: club, film: nil)
        let younger = try XCTUnwrap((1...100).compactMap { offset -> Athlete? in
            var back = veteran
            back.id += offset * 1_000
            back.age = 26
            return CampDepth.score(back, club: club, film: nil) == fit ? back : nil
        }.first)
        ledger.freeAgents = [veteran, younger]
        func chosen() throws -> Athlete {
            let signing = try XCTUnwrap(game.campSigning(at: .rb, for: club, ledger: ledger, pool: ledger.freeAgents,
                                                         excluding: [], budget: 750))
            return ledger.freeAgents[signing.index]
        }
        XCTAssertEqual(try chosen().id, younger.id)
        var season = PlayerLine()
        season.snaps = 150
        season.specialSnaps = 150
        season.puntStops = 3
        ledger.lastSeason[veteran.id] = season
        XCTAssertEqual(try chosen().id, veteran.id)
    }

    func testDraftedGuaranteesFallByRoundAndThroughTheSecondRound() {
        let expected: [(slot: Int, round: Int, guarantee: Int)] = [
            (1, 1, 4_000), (33, 2, 3_000), (48, 2, 2_600), (64, 2, 2_200),
            (80, 3, 760), (125, 4, 680), (160, 5, 360), (205, 6, 200), (253, 7, 80)
        ]
        for pick in expected {
            let quote = DraftPickQuote(slot: pick.slot, round: pick.round, annual: 1_000)
            XCTAssertEqual(quote.guaranteed, pick.guarantee, "Pick \(pick.slot), round \(pick.round)")
            XCTAssertEqual(quote.years, 4)
            XCTAssertEqual(quote.annual, 1_000)
        }
    }

    func testLateRookieQuoteBecomesTheSignedAndSavedGuarantee() throws {
        var game = Career(seed: 571)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        var board = try XCTUnwrap(game.draft)
        board.order = (0..<224).map {
            PickRight(year: board.year, round: 1 + $0 / 32, original: $0 % 32, owner: club)
        }
        board.cursor = 223
        let prospect = try XCTUnwrap(board.board.first)
        game.draft = board
        game.market?.phase = .draft
        let quote = board.quote(at: board.cursor)
        var historicalDraft = board
        historicalDraft.usesSlotPricing = nil
        XCTAssertEqual(historicalDraft.quote(at: historicalDraft.cursor).guaranteed, 750)
        try game.recordPick(prospect.id)
        let signed = try XCTUnwrap(game.market?.contracts[prospect.id])
        XCTAssertEqual(signed.guaranteed, 90)
        XCTAssertEqual(signed.guaranteed, quote.guaranteed)
        XCTAssertEqual(signed.salaries, [1_120, 1_120, 1_120, 1_120])
        XCTAssertEqual(signed.releaseCharges.reduce(0, +), 90)
        XCTAssertTrue(quote.terms.contains("$0.09M guaranteed"))
        let bytes = try PropertyListEncoder().encode(signed)
        XCTAssertEqual(try PropertyListDecoder().decode(Deal.self, from: bytes), signed)
    }

    func testDraftSlotPayAcrossRoundsAndInAnAlreadyOpenHistoricalDraft() throws {
        var game = Career(seed: 571)
        let club = game.openings[0], other = (club + 1) % 32
        try game.acceptJob(club)
        var board = try XCTUnwrap(game.draft)
        board.order = (0..<224).map {
            PickRight(year: board.year, round: 1 + $0 / 32, original: $0 % 32, owner: other)
        }
        for index in [31, 32, 65] { board.order[index].owner = club }
        board.cursor = 31
        let quotes = board.order.indices.map { board.quote(at: $0) }
        XCTAssertEqual(quotes.first?.annual, 10_970)
        XCTAssertEqual(quotes.last?.annual, 1_120)
        for (earlier, later) in zip(quotes, quotes.dropFirst()) {
            XCTAssertGreaterThanOrEqual(earlier.annual, later.annual)
            XCTAssertGreaterThanOrEqual(earlier.guaranteed, later.guaranteed)
        }
        XCTAssertEqual(board.remainingPicks(for: club).map(\.slot), [32, 33, 66])
        let index = try XCTUnwrap(board.board.firstIndex { $0.athlete.position == .wr })
        board.board[index].pinned = true
        let prospect = board.board[index]
        game.draft = board
        game.market?.phase = .draft
        var oldCareer = game
        try game.chooseProspect(prospect.id)
        let deal = try XCTUnwrap(game.market?.contracts[prospect.id])
        XCTAssertEqual(deal.salaries, Array(repeating: quotes[31].annual, count: 4))
        XCTAssertEqual(deal.guaranteed, quotes[31].guaranteed)
        XCTAssertEqual(game.draft?.remainingPicks(for: club).map(\.slot), [33, 66])
        XCTAssertEqual(game.draft?.selected.last?.draftInterest(for: club), "Our pick")
        XCTAssertEqual(game.draft?.selected.last?.draftInterest(for: other), "Pinned")

        var priorSlotDraft = board
        priorSlotDraft.rookieSalaryCap = nil
        let priorBytes = try PropertyListEncoder().encode(priorSlotDraft)
        let resumed = try PropertyListDecoder().decode(DraftOffice.self, from: priorBytes)
        XCTAssertEqual(resumed.quote(at: 0).annual, 6_200)
        XCTAssertEqual(resumed.quote(at: 223).annual, 750)

        board.usesSlotPricing = nil
        let bytes = try PropertyListEncoder().encode(board)
        let historical = try PropertyListDecoder().decode(DraftOffice.self, from: bytes)
        XCTAssertEqual(historical.quote(at: 31).annual, 930)
        XCTAssertEqual(historical.quote(at: 32).annual, 3_030)
        oldCareer.draft = historical
        try oldCareer.chooseProspect(prospect.id)
        XCTAssertEqual(oldCareer.market?.contracts[prospect.id]?.current, 930)
    }

    func testRookieWageScaleTracksTheAuditedBandsAsShareOfCap() {
        let bands: [(ClosedRange<Int>, Double)] = [
            (1...1, 4.30), (2...8, 3.55), (9...16, 2.05), (17...32, 1.55),
            (33...48, 1.00), (49...64, 0.70), (65...96, 0.60), (97...224, 0.48)
        ]
        for cap in [200_000, LeagueMarket.standardCap, 320_000] {
            for (picks, expected) in bands {
                let total = picks.reduce(0) { $0 + RookieScale.annual(slot: $1, cap: cap) }
                let share = 100 * Double(total) / (Double(cap) * Double(picks.count))
                XCTAssertEqual(share, expected, accuracy: 0.04, "Picks \(picks), cap \(cap)")
            }
        }
        XCTAssertGreaterThan(RookieScale.annual(slot: 256), RookieScale.undraftedAnnual)
    }

    func testRookiePayQuoteUsesTheCapSetForItsDraft() throws {
        var game = Career(seed: 571)
        var board = try XCTUnwrap(game.draft)
        board.order = (0..<224).map { PickRight(year: board.year, round: 1 + $0 / 32, original: $0 % 32, owner: 0) }
        board.rookieSalaryCap = 300_000
        let newBoard = try PropertyListDecoder().decode(DraftOffice.self, from: PropertyListEncoder().encode(board))
        XCTAssertEqual(newBoard.quote(at: 0).annual, 12_900)
        XCTAssertEqual(newBoard.quote(at: 223).annual, 1_320)
        XCTAssertEqual(RookieScale.annual(slot: 256, cap: 300_000), 1_290)

        board.order = []
        board.finalFirstRoundSlots = Array(1...32)
        game.draft = board
        let first = PickRight(year: board.year, round: 1, original: 0, owner: 0)
        XCTAssertEqual(game.knownDraftSlot(first)?.annual, 10_970, "A draft that has not opened reserves the current league cap.")
    }

    func testDraftReserveFollowsTheSeatThroughTradeAndSelection() throws {
        var game = Career(seed: 571)
        let user = game.openings[0]
        try game.acceptJob(user)
        var club = game.clubs[user], ledger = try XCTUnwrap(game.market)
        club.players = Position.allCases.flatMap { club.depth(at: $0).prefix($0.minimumRosterDepth) }
        for p in club.players { ledger.contracts[p.id] = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even) }
        ledger.phase = .freeAgency
        game.pickRights = []
        let withoutPicks = game.signingRoom(ledger, club: club, signing: .wr)
        let year = game.year + 1, rival = (user + 1) % 32
        var order = (1...7).flatMap { round in (0..<32).map { PickRight(year: year, round: round, original: $0, owner: rival) } }
        order[2].owner = user
        order[192].owner = user
        game.pickRights = order
        let earlyBudget = RookieScale.annual(slot: 1) + RookieScale.annual(slot: 193)
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), withoutPicks - earlyBudget + 2 * 750)
        game.draft?.order = order
        ledger.phase = .draft
        let third = RookieScale.annual(slot: 3)
        let onClock = game.signingRoom(ledger, club: club, signing: .wr)
        XCTAssertEqual(onClock, withoutPicks - third - RookieScale.annual(slot: 193) + 2 * 750)
        let rookie = try XCTUnwrap(game.draft?.board.first?.athlete)
        club.players.append(rookie)
        ledger.contracts[rookie.id] = try Deal(annual: third, years: 4, guaranteed: third, shape: .even)
        game.draft?.cursor = 3
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), onClock)
        game.draft?.order[4].owner = user
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), onClock - RookieScale.annual(slot: 5) + 750)

        var full = game.clubs[user]
        full.players.removeAll { $0.position == .p }
        for p in full.players { ledger.contracts[p.id] = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even) }
        let livePool = RookieScale.annual(slot: 5) + RookieScale.annual(slot: 193)
        XCTAssertEqual(game.signingRoom(ledger, club: full, signing: .wr),
                       ledger.cap - ledger.committed(full) - livePool - 750)
    }

    func testOverlappingUnsignedClassesCarryFourSeasonsOfPayAndRosterSpots() throws {
        var game = Career(seed: 571)
        let user = game.openings[0]
        try game.acceptJob(user)
        var club = game.clubs[user], ledger = try XCTUnwrap(game.market)
        club.players = []
        ledger.phase = .freeAgency
        game.pickRights = []
        let spring = game.year + 1
        func rooms() -> [Int] {
            (0..<6).map { game.signingRoom(ledger, club: club, signing: .wr, offset: $0) }
        }
        let empty = rooms()
        let thisYear = PickRight(year: spring, round: 1, original: user, owner: user)
        let nextYear = PickRight(year: spring + 1, round: 2, original: user, owner: user)
        game.pickRights = [thisYear, nextYear]
        let first = RookieScale.annual(slot: 1) - 750, second = RookieScale.annual(slot: 33) - 750
        let cost = zip(empty, rooms()).map { $0 - $1 }
        XCTAssertEqual(cost, [first, first + second, first + second, first + second, second, 0])

        game.draft?.order = [thisYear]
        ledger.phase = .draft
        let beforePick = rooms()
        let rookie = try XCTUnwrap(game.draft?.board.first?.athlete)
        ledger.contracts[rookie.id] = try Deal(annual: first + 750, years: 4, guaranteed: first + 750, shape: .even)
        club.players.append(rookie)
        game.draft?.cursor = 1
        XCTAssertEqual(rooms(), beforePick)
        ledger.phase = .camp
        XCTAssertEqual(rooms(), beforePick)
        game.pickRights?[1].owner = (user + 1) % 32
        XCTAssertEqual(zip(rooms(), beforePick).map { $0 - $1 }, [0, second, second, second, second, 0])
    }

    func testRivalOpeningQuarterbackDependsOnSchemeAndTheGMRetainsTheirOwnOrder() throws {
        var base = Career(seed: 1027)
        let gm = base.openings[0]
        try base.acceptJob(gm)
        let rival = (gm + 1) % base.clubs.count
        base.market?.phase = .camp
        let quarterbacks = base.clubs[rival].depth(at: .qb)
        let quick = quarterbacks[0].id, vertical = quarterbacks[1].id
        for i in base.clubs[rival].players.indices where base.clubs[rival].players[i].position == .qb {
            var p = base.clubs[rival].players[i]
            p.weeksOut = 0
            if p.id == quick || p.id == vertical {
                p.skills = Skills(power: p.id == vertical ? 97 : 55, speed: 72, technique: 85,
                    awareness: p.id == quick ? 97 : 55, hands: 65, stamina: 88)
                p.style.vertical = p.id == vertical ? 0.95 : 0.05
            } else { p.skills = Skills(power: 35, speed: 35, technique: 35, awareness: 35, hands: 35, stamina: 35) }
            base.clubs[rival].players[i] = p
        }
        for (scheme, expected) in [(Attack.spread, vertical), (.quick, quick)] {
            var game = base
            game.clubs[rival].plan.offense = scheme
            try game.completeCampRoster(for: rival)
            XCTAssertEqual(game.clubs[rival].depth(at: .qb).first?.id, expected)
            var fixture = try FootballGame(home: game.clubs[rival], away: game.clubs[gm], seed: 803)
            XCTAssertGreaterThan(fixture.finish().players[expected]?.attempts ?? 0, 0)
            if scheme == .spread {
                let decision = try XCTUnwrap(game.openingDepthReports?[rival]?.first { $0.starter == vertical })
                XCTAssertEqual(decision.reserve, quick)
                XCTAssertTrue(decision.detail.contains("vertical passer"))
                // The club page shows each filed note with the GM club's read beside the names (#260).
                let headlines = game.openingDepthHeadlines(for: rival).map(game.openingDepthNote)
                XCTAssertTrue(game.clubReport(rival).contains { $0.lines == headlines })
                var next = game
                next.year += 1
                next.market?.phase = .season
                next.teamStatistics = [rival: [:]]
                let player = try XCTUnwrap(next.clubs[rival].depth(at: .qb).first)
                XCTAssertTrue(next.openingDepthFile(for: player, club: rival).last?.contains("0 attempts") == true)
                var tape = PlayerLine()
                tape.snaps = 49; tape.attempts = 22; tape.passYards = 197
                next.teamStatistics?[rival]?[player.id] = tape
                XCTAssertTrue(next.openingDepthFile(for: player, club: rival).last?.contains("22 attempts for 197 yards") == true)
            }
        }
        let before = base.clubs[gm].depth(at: .qb).reversed().map(\.id)
        for id in before.reversed() { base.clubs[gm].move(id, to: 0) }
        try base.completeCampRoster(for: gm)
        let kept = Set(base.clubs[gm].players.map(\.id))
        XCTAssertEqual(base.clubs[gm].depth(at: .qb).map(\.id), before.filter { kept.contains($0) })
        XCTAssertNil(base.openingDepthReports?[gm])
    }

    func testPositionFilmCanDecideAStartingJobWhilePuntCoverageCanEarnARosterPlace() throws {
        var game = Career(seed: 27)
        var club = game.clubs[0]
        let evaluator = game.staffMember(.scouting, club: 0)
        let quality = (evaluator?.evaluation ?? 65) + (evaluator?.specialty == .qb ? 8 : 0)
        var p = club.depth(at: .qb)[0]
        p.weeksOut = 0
        var pair: [Athlete] = []
        let role = PlayerRole.preferred(at: .qb, in: club.plan)
        for id in 50_000..<53_000 {
            p.id = id
            // Choose players whose overall read and role read both match the truth at every evidence level used here.
            let reads = [0, 15, 30].map { evidence in
                Evaluation.skillRead(p, observer: 0, margin: Evaluation.observationMargin(evidence: evidence, scoutQuality: quality))
            }
            if [0, 30].allSatisfy({ Evaluation.grade(p, observer: 0, evidence: $0, scoutQuality: quality) == p.grade }),
               reads.allSatisfy({ role.estimate(p, baseline: p.grade, read: $0) == role.estimate(p, baseline: p.grade) }) { pair.append(p) }
            if pair.count == 2 { break }
        }
        XCTAssertEqual(pair.count, 2)
        club.players = pair
        var coverage = PlayerLine()
        coverage.snaps = 30; coverage.specialSnaps = 30; coverage.puntStops = 3
        game.preseasonStatistics = [pair[1].id: coverage]
        XCTAssertTrue(game.setRivalOpeningDepth(&club, previousSeason: [:]).isEmpty)
        XCTAssertEqual(club.players.map(\.id), pair.map(\.id))
        var passing = PlayerLine()
        passing.snaps = 30; passing.attempts = 25; passing.passYards = 320; passing.passTD = 3
        game.preseasonStatistics = [pair[1].id: passing]
        let decision = try XCTUnwrap(game.setRivalOpeningDepth(&club, previousSeason: [:]).first)
        XCTAssertEqual(club.players[0].id, pair[1].id)
        XCTAssertTrue(decision.detail.contains("Preseason work"))
        club.players = pair
        game.preseasonStatistics = [:]
        XCTAssertTrue(try XCTUnwrap(game.setRivalOpeningDepth(&club, previousSeason: [pair[1].id: passing]).first).detail.contains("Last season"))
    }

    func testClubHeadlinesIncludeCloseFilmDecisionsAndKeepTheOtherPlayerFiles() {
        var game = Career(seed: 33)
        let players = Array(game.clubs[0].players.prefix(10))
        let causes: [OpeningDepthBasis] = [.role, .role, .season, .role, .preseason]
        let decisions = causes.enumerated().map { index, basis in
            OpeningDepthDecision(year: game.year, starter: players[index].id, reserve: players[index + 5].id,
                                 detail: "Contest \(index)", basis: basis)
        }
        game.openingDepthReports = [0: decisions]
        XCTAssertEqual(game.openingDepthHeadlines(for: 0).map(\.starter), [players[0].id, players[2].id, players[4].id])
        XCTAssertEqual(game.openingDepthFile(for: players[1], club: 0).first, "Contest 1")
        game.openingDepthReports?[0] = Array(decisions.prefix(2))
        XCTAssertEqual(game.openingDepthHeadlines(for: 0), Array(decisions.prefix(2)))
    }
    func testSigningRoomFundsTheSameFlexibleFiftyThreeAsCutdown() throws {
        var game = Career(seed: 571)
        let user = game.openings[0]
        try game.acceptJob(user)
        var club = game.clubs[user]
        var ledger = try XCTUnwrap(game.market)
        // Guarantee all 53 locations for this season, then leave one flex spot to fill.
        for p in club.players { ledger.contracts[p.id] = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even) }
        let bubble = try XCTUnwrap(club.players.lastIndex { $0.position == .lb })
        club.players.remove(at: bubble)
        let room = ledger.cap - ledger.committed(club)
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), room)
        // A sixth receiver cannot substitute for an absent punter.
        club.players.removeAll { $0.position == .p }
        let noPunter = ledger.cap - ledger.committed(club)
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), noPunter - 750)
        // An overstocked room still cannot cover that specialist vacancy.
        var extra = try XCTUnwrap(club.players.first { $0.position == .wr })
        extra.id = 992_299
        club.players.append(extra)
        ledger.contracts[extra.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), ledger.cap - ledger.committed(club) - 750)
    }

    func testCampWeekProducesLeagueEvidenceAndRecoversExistingInjuries() throws {
        var game = Career(seed: 973)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.market?.phase = .camp
        let player = game.clubs[user].players[0].id
        game.clubs[user].players[0].weeksOut = 3
        try game.playPreseason()
        XCTAssertEqual(game.clubs[user].players[0].weeksOut, 2)
        XCTAssertNil(game.preseasonStatistics?[player])
        for team in game.clubs {
            XCTAssertTrue(team.players.contains { (game.preseasonStatistics?[$0.id]?.snaps ?? 0) > 0 })
        }
        XCTAssertTrue(game.statistics.isEmpty)
        let afterWeek = game
        let projection = try game.campProjection(for: user)
        XCTAssertEqual(game, afterWeek)
        try game.completeCampRoster(for: user)
        XCTAssertEqual(Set(game.clubs[user].players.map(\.id)), Set(projection.players.filter { $0.decision != .release }.map(\.id)))
        XCTAssertEqual(game.market!.cap - game.market!.committed(game.clubs[user]), projection.capRoom)
    }

    func testCutdownShowsChargedCleanAndUnchartedProtectionForLinemen() throws {
        var game = Career(seed: 76_314)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        let tackle = game.clubs[club].depth(at: .ot)[0], guardPlayer = game.clubs[club].depth(at: .og)[0]
        let center = game.clubs[club].depth(at: .c)[0]
        var line = PlayerLine(), film = FilmCounts(), protection = SackProtection()
        line.snaps = 9
        film.passBlocks = 2
        film.pressuresAllowed = 1
        film.blockingReference = PressureReference(deep: false, helped: false, manPressure: false, pressured: true)
        line.film = film
        game.preseasonStatistics = [center.id: line]
        protection.record(sack: false)
        film.sackProtection = protection
        line.film = film
        game.preseasonStatistics?[guardPlayer.id] = line
        protection.record(sack: true)
        film.sackProtection = protection
        line.film = film
        game.preseasonStatistics?[tackle.id] = line

        let players = try game.campProjection(for: club).players
        let charged = try XCTUnwrap(players.first { $0.athlete.id == tackle.id }?.evidence)
        XCTAssertTrue(charged.hasPrefix("1 sack allowed · 2 charted pass blocks"))
        XCTAssertEqual(charged.components(separatedBy: "1 pressure allowed").count, 2)
        XCTAssertTrue(charged.contains("1 recorded vs 0.1 expected"))
        let partial = try XCTUnwrap(players.first { $0.athlete.id == guardPlayer.id }?.evidence)
        XCTAssertTrue(partial.hasPrefix("0 sacks allowed · 1 charted pass block · 1 uncharted"))
        let legacy = try XCTUnwrap(players.first { $0.athlete.id == center.id }?.evidence)
        XCTAssertTrue(legacy.hasPrefix("Sacks allowed uncharted · 2 pass blocks"))
        XCTAssertFalse(legacy.contains("0 sacks allowed"))
    }

    func testProtectionShowsOnlyThePeopleWhoChangePlacesAndUndoRestoresTheStaffRoster() throws {
        var game = Career(seed: 18_914)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        let reserve = try XCTUnwrap(game.clubs[club].depth(at: .cb).last)
        for id in 91_000..<91_003 {
            var candidate = reserve
            candidate.id = id
            game.clubs[club].players.append(candidate)
            game.market?.contracts[id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        }
        let staff = try game.campProjection(for: club)
        XCTAssertNil(staff.protectionSummary)
        let bubble = try XCTUnwrap(staff.players.first { $0.athlete.position == .cb && $0.decision == .release })
        try game.setCampProtection(bubble.id, keep: true)
        let plan = try game.campProjection(for: club)
        let original = Set(staff.players.filter { $0.decision != .release }.map(\.id))
        let projected = Set(plan.players.filter { $0.decision != .release }.map(\.id))
        XCTAssertTrue(projected.contains(bubble.id))
        XCTAssertEqual(Set(plan.protectionChanges.map(\.athlete.id)), original.symmetricDifference(projected))
        XCTAssertEqual(plan.protectionChanges.first { $0.athlete.id == bubble.id }?.decision, .keep)
        var approved = game
        try approved.completeCampRoster(for: club)
        XCTAssertEqual(Set(approved.clubs[club].players.map(\.id)), projected)
        try game.setCampProtection(bubble.id, keep: false)
        let restored = try game.campProjection(for: club)
        XCTAssertNil(restored.protectionSummary)
        XCTAssertEqual(Set(restored.players.filter { $0.decision != .release }.map(\.id)), original)
        let starter = try XCTUnwrap(staff.players.first { $0.decision == .keep })
        try game.setCampProtection(starter.id, keep: true)
        XCTAssertNil(try game.campProjection(for: club).protectionSummary)
    }

    func testDifferentCutsAndCancelledSigningsAreNamedEvenForAlternativeEmergencyPlayersWithTheSameID() throws {
        let team = Career(seed: 91).clubs[0]
        let corner = try XCTUnwrap(team.depth(at: .cb).last), safety = try XCTUnwrap(team.depth(at: .s).last)
        var blocker = try XCTUnwrap(team.depth(at: .og).last), receiver = try XCTUnwrap(team.depth(at: .wr).last)
        blocker.id = 10_000_002
        receiver.id = blocker.id
        let impacts = CampRosterChange.compare(staff: [safety, blocker], proposed: [corner, receiver], inCamp: [corner.id, safety.id])
        XCTAssertEqual(impacts.map(\.decision), [.keep, .sign, .release, .skipSigning])
        XCTAssertEqual(impacts.map(\.athlete.name), [corner.name, receiver.name, safety.name, blocker.name])
        XCTAssertEqual(Set(impacts.map(\.id)).count, 4)
        let plan = CampProjection(players: [], capRoom: 2_500, protectionChanges: impacts)
        XCTAssertEqual(plan.protectionSummary, "4 changes to the proposed 53")
    }

    func testCutdownDistinguishesDowningALivePuntFromTacklingAReturner() throws {
        var game = Career(seed: 73_122)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        let depth = game.clubs[club].depth(at: .cb)
        let early = depth[0], multiple = depth[1], other = depth[2]
        var line = PlayerLine()
        line.snaps = 7
        line.specialSnaps = 7
        game.preseasonStatistics = [other.id: line]
        line.puntsDowned = 1
        game.preseasonStatistics?[early.id] = line
        line.puntsDowned = 2
        line.puntStops = 2
        game.preseasonStatistics?[multiple.id] = line
        let plan = try game.campProjection(for: club)
        func evidence(_ id: Int) throws -> String {
            try XCTUnwrap(plan.players.first { $0.id == id }?.evidence)
        }
        XCTAssertTrue(try evidence(early.id).contains("1 punt downed in coverage"))
        XCTAssertFalse(try evidence(early.id).contains("coverage stops"))
        XCTAssertTrue(try evidence(multiple.id).contains("2 punts downed in coverage · 2 punt coverage stops"))
        XCTAssertFalse(try evidence(other.id).contains("downed"))
        line.puntsDowned = 0
        XCTAssertNil(line.downedPuntFact)
    }

    func testComparableReservesCanWinASpotOnPuntCoverage() throws {
        let game = Career(seed: 33)
        var club = game.clubs[0]
        var safety = club.depth(at: .s)[0]
        safety.age = 24
        club.players.removeAll { $0.position == .s }
        // Match the scout's grade as well as the underlying attributes.
        let observed = Evaluation.grade(safety, observer: club.id)
        var candidates: [Athlete] = []
        for id in 40_000..<45_000 {
            safety.id = id
            if Evaluation.grade(safety, observer: club.id) == observed { candidates.append(safety) }
            if candidates.count == 8 { break }
        }
        XCTAssertEqual(candidates.count, 8)
        club.players += candidates
        let starter = try CampDepth(club: club, film: [:], protected: [])
        let bubble = try XCTUnwrap(starter.order[.s]?.last)
        XCTAssertFalse(starter.order[.s]!.prefix(starter.slots[.s]!).contains { $0.id == bubble.id })
        var film = PlayerLine()
        film.snaps = 36
        film.specialSnaps = 30
        film.puntStops = 3
        let reviewed = try CampDepth(club: club, film: [bubble.id: film], protected: [])
        XCTAssertTrue(reviewed.order[.s]!.prefix(reviewed.slots[.s]!).contains { $0.id == bubble.id })
        XCTAssertEqual(reviewed.slots.values.reduce(0,+), 53)
    }
}
