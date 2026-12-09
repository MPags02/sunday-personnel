import XCTest
@testable import PersonnelCore

final class ContractTests: XCTestCase {
    func testNumericalValuationPreservesTheSameInputsWithLiveAndEarlierFilm() throws {
        let game = Career(seed: 67_304)
        let home = game.clubs[0], away = game.clubs[1]
        var match = try FootballGame(home: home, away: away, seed: 4_450)
        let result = match.finish()
        let baseline = FilmBaseline(intercept: 1.5, slope: 0.08, players: 32)
        var compared = 0, earlier = 0
        for player in away.players {
            guard let line = result.players[player.id], line.snaps > 0 else { continue }
            let history = [PlayerSeason(year: game.year - 2, club: away.id, line: line)]
            func value(_ current: PlayerLine?, includesEvidence: Bool) -> Valuation {
                Evaluation.value(player, to: home, line: current, cap: LeagueMarket.standardCap, priorSeasons: history,
                                 lastFullSeason: game.year - 1, includesEvidence: includesEvidence,
                                 filmBaseline: baseline)
            }
            for current in [nil, line] {
                let full = value(current, includesEvidence: true)
                let numeric = value(current, includesEvidence: false)
                XCTAssertFalse(full.evidence.isEmpty)
                XCTAssertEqual(numeric, Valuation(estimate: full.estimate, projectedGrade: full.projectedGrade,
                                                  expectedRole: full.expectedRole, fit: full.fit, evidence: "",
                                                  earlierFilmYear: full.earlierFilmYear, receiving: full.receiving))
                if current == nil, full.earlierFilmYear != nil { earlier += 1 }
                compared += 1
            }
        }
        XCTAssertGreaterThan(compared, 30)
        XCTAssertGreaterThan(earlier, 5)
    }

    func testRunningBackPriceRespondsToReceivingWorkAlongsideCarries() {
        let game = Career(seed: 67304)
        let team = game.clubs[0], back = game.clubs[1].depth(at: .rb)[0]
        func value(_ line: PlayerLine) -> Valuation {
            Evaluation.value(back, to: team, line: line, cap: LeagueMarket.standardCap, assessedGrade: 85)
        }
        var runner = PlayerLine()
        runner.rushes = 200; runner.rushYards = 800
        let rushOnly = value(runner)
        var strong = runner
        strong.targets = 100; strong.catches = 80; strong.receivingYards = 950
        var weak = strong; weak.receivingYards = 300
        XCTAssertGreaterThan(value(strong).estimate, rushOnly.estimate)
        XCTAssertLessThan(value(weak).estimate, rushOnly.estimate)
        XCTAssertEqual(value(strong).expectedRole, value(weak).expectedRole)
        XCTAssertTrue(value(strong).evidence.contains("80/100 rec/tgt · 950 rec yd"))
        runner.rushYards = 1_000
        XCTAssertEqual(value(runner).projectedGrade - rushOnly.projectedGrade, 2, accuracy: 0.0001)
    }

    func testRunningBackPricesSeparateCatchableChancesFromUnknownOrMissedThrows() {
        let game = Career(seed: 84217)
        let team = game.clubs[0], back = game.clubs[1].depth(at: .rb)[0]
        func value(_ line: PlayerLine) -> Valuation {
            Evaluation.value(back, to: team, line: line, cap: LeagueMarket.standardCap, assessedGrade: 85)
        }
        var film = PlayerLine()
        film.targets = 40; film.catches = 30; film.receivingYards = 300
        var tape = FilmCounts(); tape.firstReads = 40; tape.catchableTargets = 32
        film.film = tape
        var poorPassing = film
        poorPassing.targets += 40
        XCTAssertEqual(value(poorPassing).projectedGrade, value(film).projectedGrade, accuracy: 0.0001)
        XCTAssertTrue(value(poorPassing).evidence.contains("32/80 catchable"))
        var partial = poorPassing
        partial.partialCatchability = CatchabilitySample(targets: 40, catchable: 32, drops: 2)
        var unknown = poorPassing; unknown.film = nil
        XCTAssertLessThan(value(partial).projectedGrade, value(poorPassing).projectedGrade)
        XCTAssertTrue(value(partial).evidence.contains("32/40 catchable"))
        XCTAssertFalse(value(unknown).evidence.contains("catchable"))
        var noChance = PlayerLine()
        noChance.targets = 30; noChance.film = FilmCounts(); noChance.film?.firstReads = 30
        XCTAssertEqual(value(noChance).projectedGrade, value(PlayerLine()).projectedGrade, accuracy: 0.0001)
        var single = PlayerLine(); single.targets = 1; single.catches = 1; single.receivingYards = 80
        XCTAssertLessThan(value(single).projectedGrade - value(PlayerLine()).projectedGrade, 0.1)
    }

    func testReceiverAndCornerPayPreservesOrdinaryJobsAndRewardsPremiumFilm() {
        let game = Career(seed: 103)
        for position in [Position.wr, .cb] {
            var club = game.clubs[0]
            club.players.removeAll { $0.position == position }
            var player = game.clubs[1].depth(at: position)[0]
            player.age = 25
            var ordinaryFilm = PlayerLine()
            ordinaryFilm.snaps = 600
            var coverage = FilmCounts()
            coverage.coverageReads = 110
            coverage.openWindowsAllowed = 48
            ordinaryFilm.film = coverage
            ordinaryFilm.targets = 100
            ordinaryFilm.catches = 62
            ordinaryFilm.receivingYards = 700
            var strongFilm = ordinaryFilm
            strongFilm.catches = 81
            strongFilm.receivingYards = 1_350
            strongFilm.film?.openWindowsAllowed = 24

            func price(_ skill: Double, film: PlayerLine) -> Valuation {
                player.skills = Skills(power: skill, speed: skill, technique: skill, awareness: skill, hands: skill, stamina: skill)
                return Evaluation.value(player, to: club, line: film, cap: LeagueMarket.standardCap)
            }
            let ordinary = price(66, film: ordinaryFilm)
            let original = Double(position.starterSalary) * pow((ordinary.projectedGrade - 45) / 33, 2.35)
            XCTAssertEqual(ordinary.expectedRole, 1)
            XCTAssertEqual(ordinary.estimate, Int(original / 50) * 50)
            let starter = price(85, film: ordinaryFilm)
            let elite = price(98, film: ordinaryFilm)
            XCTAssertGreaterThan(elite.estimate, starter.estimate)
            // Premium film raises the price while the projection is still inside the 99 scale.
            // Choose the best skill whose productive projection stays below the top of the scale.
            let skill = stride(from: 94.0, through: 80, by: -1).first { price($0, film: strongFilm).projectedGrade < 98 } ?? 80
            let solid = price(skill, film: ordinaryFilm)
            let productive = price(skill, film: strongFilm)
            XCTAssertLessThan(productive.projectedGrade, 99)
            XCTAssertGreaterThan(productive.projectedGrade, 88)
            XCTAssertGreaterThan(productive.estimate, solid.estimate)
            let oldPremium = Double(position.starterSalary) * pow((productive.projectedGrade - 45) / 33, 2.35)
            XCTAssertLessThan(Double(productive.estimate), oldPremium * 0.86)
        }
    }

    func testPremiumTacklePayKeepsTheStarterScaleAndPricesProtectionFilm() throws {
        let game = Career(seed: 103)
        var team = game.clubs[0], tackle = game.clubs[1].depth(at: .ot)[0]
        team.players.removeAll { $0.position == .ot }
        tackle.age = 25
        func valuation(_ rating: Double, pressures: Int) -> Valuation {
            tackle.skills = Skills(power: rating, speed: rating, technique: rating, awareness: rating, hands: rating, stamina: rating)
            var film = FilmCounts(), line = PlayerLine()
            film.passBlocks = 240
            film.pressuresAllowed = pressures
            line.film = film
            line.snaps = 550
            return Evaluation.value(tackle, to: team, line: line, cap: LeagueMarket.standardCap)
        }
        let ordinary = valuation(65, pressures: 48)
        let original = Double(Position.ot.starterSalary) * pow((ordinary.projectedGrade - 45) / 33, 2.35)
        XCTAssertEqual(ordinary.expectedRole, 1)
        XCTAssertEqual(ordinary.estimate, Int(original / 50) * 50)

        let starter = valuation(85, pressures: 48)
        let elite = valuation(98, pressures: 48)
        let strongFilm = valuation(98, pressures: 20)
        XCTAssertGreaterThan(elite.estimate, starter.estimate)
        // Protection film raises the price while the projection is still inside the 99 scale.
        let skill = stride(from: 94.0, through: 80, by: -1).first { valuation($0, pressures: 20).projectedGrade < 98 } ?? 80
        let solid = valuation(skill, pressures: 48)
        let protective = valuation(skill, pressures: 20)
        XCTAssertLessThan(protective.projectedGrade, 99)
        XCTAssertGreaterThan(protective.projectedGrade, 88)
        XCTAssertGreaterThan(protective.estimate, solid.estimate)
        // An elite starting tackle is a premium contract in roughly the observed OT cap band.
        XCTAssertGreaterThan(elite.estimate, LeagueMarket.standardCap / 10)
        XCTAssertLessThan(elite.estimate, LeagueMarket.standardCap * 14 / 100)
        let rookie = try XCTUnwrap(RookieScale.undraftedOffer(for: strongFilm))
        XCTAssertEqual(rookie.years, RookieScale.undraftedYears)
        XCTAssertEqual(rookie.originalAnnual, 750)
    }

    func testQuarterbackValuationUsesQuarterbackWorkWhenThePlayerCoveredAnotherPosition() throws {
        var game = Career(seed: 11)
        let club = game.openings[2]
        try game.acceptJob(club)
        let quarterback = game.clubs[club].depth(at: .qb)[1]
        var line = PlayerLine()
        line.snaps = 119
        func value(_ line: PlayerLine) -> Valuation {
            game.statistics[quarterback.id] = line
            return game.evaluation(of: quarterback, for: club)
        }
        let baseline = value(line)
        var film = FilmCounts()
        film.passBlocks = 13
        film.pressuresAllowed = 0
        line.film = film
        let emergency = value(line)
        XCTAssertEqual(emergency.estimate, baseline.estimate)
        XCTAssertEqual(emergency.projectedGrade, baseline.projectedGrade)
        XCTAssertTrue(emergency.evidence.contains("No recorded pass attempts."))
        film.coverageReads = 10
        line.film = film
        XCTAssertEqual(value(line).estimate, baseline.estimate)
        line.sacksTaken = 1
        XCTAssertTrue(value(line).evidence.contains("1 sack."))
        line.attempts = 123
        line.passYards = 1_061
        line.interceptions = 1
        let playing = value(line)
        XCTAssertGreaterThan(playing.estimate, emergency.estimate)
        XCTAssertTrue(playing.evidence.contains("1061 yards, 1 interception and 1 sack."))
    }

    func testInjuredReserveCannotChangeTheLeagueTagPriceOrThePlayerSalaryFloor() throws {
        var league = Career(seed: 114)
        let club = league.openings[0]
        try league.acceptJob(club)
        let safeties = league.clubs[club].depth(at: .s), star = safeties[0], candidate = safeties[1]
        let starDeal = try Deal(annual: 30_000, years: 2, guaranteed: 10_000, shape: .even)
        let small = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even)
        league.market?.contracts[star.id] = starDeal
        league.market?.contracts[candidate.id] = small
        let index = try XCTUnwrap(league.clubs[club].players.firstIndex { $0.id == star.id })
        league.clubs[club].players[index].weeksOut = 3
        let price = try XCTUnwrap(league.market?.tagPrice(candidate, clubs: league.clubs))
        try league.placeOnIR(star.id)
        XCTAssertEqual(league.market?.tagPrice(candidate, clubs: league.clubs), price)
        XCTAssertEqual(league.market?.tagPrice(star, clubs: league.clubs), 36_000)
        league.week = 23
        league.market?.phase = .review
        try league.openRetention()
        XCTAssertEqual(league.market?.frozenTagPrices?[Position.s.rawValue], price)
        XCTAssertEqual(league.market?.tagPrice(candidate, clubs: league.clubs), price)
    }

    func testSparseCoverageUsesOnlyChartedReadsAndActualTargets() throws {
        var game = Career(seed: 91_783)
        let club = game.openings[0]
        try game.acceptJob(club)
        var safety = game.clubs[club].depth(at: .s)[0]
        safety.weeksOut = 3
        let corner = game.clubs[club].depth(at: .cb)[0]
        var legacy = PlayerLine()
        legacy.snaps = 230
        game.market?.lastSeason[safety.id] = legacy
        game.statistics[corner.id] = legacy
        var current = PlayerLine(), film = FilmCounts(), reference = CoverageReference()
        current.snaps = 20
        film.coverageReads = 1
        reference.reads = 1
        reference.expectedHundredths = 4
        film.assignments = ProAssignments()
        film.assignments?.coverageReference = reference
        func evidence(_ chart: FilmCounts) -> String {
            current.film = chart
            game.statistics[safety.id] = current
            return game.evaluation(of: safety, for: club).evidence
        }
        let onlyRead = evidence(film)
        XCTAssertTrue(onlyRead.contains("1 charted first read · window stayed closed · no target recorded."))
        XCTAssertFalse(onlyRead.contains("0.0 expected"))
        XCTAssertFalse(game.evaluation(of: corner, for: club).evidence.contains("first read"))
        film.timesTargeted = 1
        film.openWindowsAllowed = 1
        XCTAssertTrue(evidence(film).contains("receiver got open · no catch on the only target."))
        film.catchesAllowed = 1
        XCTAssertTrue(evidence(film).contains("catch on the only target."))
        film.coverageReads = 10
        film.timesTargeted = 4
        reference.reads = 10
        reference.expectedHundredths = 250
        film.assignments?.coverageReference = reference
        let full = evidence(film)
        XCTAssertTrue(full.contains("1/10 first-read windows allowed · 1 catch on 4 targets."))
        XCTAssertTrue(full.contains("2.5 expected open windows on 10 comparable first reads."))
    }

    func testSecondReadOnlyReceiverAndDefenderHaveNoEmptyDenominators() throws {
        var game = Career(seed: 91_783)
        let club = game.openings[0]
        try game.acceptJob(club)
        let receiver = game.clubs[club].depth(at: .wr)[0]
        var line = PlayerLine(), film = FilmCounts(), second = SecondRouteWork()
        line.snaps = 5
        line.targets = 1
        second.reads = 1
        second.openings = 1
        XCTAssertEqual(second.defending, "Second-read coverage · closed 0/1 · no targets")
        XCTAssertEqual(second.receiving, "Second read · open on 1/1 · no targets")
        second.targets = 1
        film.assignments = ProAssignments()
        film.assignments?.secondRoutes = second
        line.film = film
        game.statistics[receiver.id] = line
        let evidence = game.evaluation(of: receiver, for: club).evidence
        XCTAssertTrue(evidence.contains("Second read · open on 1/1 · 0/1 caught"))
        XCTAssertFalse(evidence.contains("of 0 first reads"))
        XCTAssertFalse(SecondRouteWork().defending.contains("0/0"))
    }

    func testARealVacancyCarriesStarterValueAlongsideStrongerTeammates() {
        let league = Career(seed: 105)
        let skills = Skills(power: 81, speed: 81, technique: 81, awareness: 81, hands: 81, stamina: 81)
        let elite = Skills(power: 93, speed: 93, technique: 93, awareness: 93, hands: 93, stamina: 93)
        for position in [Position.wr, .ot, .cb, .lb, .te, .qb] {
            var team = league.clubs[30], candidate = league.clubs[2].depth(at: position)[0]
            candidate.skills = skills
            team.plan.offense = position == .te ? .protected : .spread
            team.plan.nickelRate = 0.8
            let seats = position == .te ? 2 : position.startingJobs
            let incumbents = team.depth(at: position).prefix(seats)
            team.players.removeAll { $0.position == position }
            let empty = Evaluation.value(candidate, to: team, line: nil, cap: LeagueMarket.standardCap)
            for (index, var peer) in incumbents.enumerated() {
                peer.skills = elite
                team.players.append(peer)
                let quote = Evaluation.value(candidate, to: team, line: nil, cap: LeagueMarket.standardCap)
                if index + 1 < seats {
                    XCTAssertEqual(quote.estimate, empty.estimate)
                    XCTAssertEqual(quote.expectedRole, empty.expectedRole)
                    XCTAssertTrue(quote.fit.contains("open."))
                } else {
                    XCTAssertLessThan(quote.expectedRole, empty.expectedRole)
                    XCTAssertLessThan(quote.estimate, empty.estimate)
                }
            }
        }
    }

    func testTemporaryOpportunityFollowsTheStarterOntoInjuredReserve() throws {
        var game = Career(seed: 553)
        let club = game.openings[0]
        try game.acceptJob(club)
        let position = Position.ot
        let starter = game.clubs[club].depth(at: position)[0]
        var candidate = game.clubs[(club + 1) % 32].depth(at: position)[0]
        candidate.skills = Skills(power: 78, speed: 78, technique: 78, awareness: 78, hands: 78, stamina: 78)
        let elite = Skills(power: 94, speed: 94, technique: 94, awareness: 94, hands: 94, stamina: 94)
        let starters = Set(game.clubs[club].depth(at: position).prefix(2).map(\.id))
        game.clubs[club].players.removeAll { $0.position == position && !starters.contains($0.id) }
        for i in game.clubs[club].players.indices where starters.contains(game.clubs[club].players[i].id) {
            game.clubs[club].players[i].skills = elite
        }
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == starter.id })
        let healthy = game.evaluation(of: candidate, for: club)
        game.clubs[club].players[index].weeksOut = 1
        let short = game.evaluation(of: candidate, for: club)
        game.clubs[club].players[index].weeksOut = 6
        let long = game.evaluation(of: candidate, for: club)
        XCTAssertGreaterThan(short.expectedRole, healthy.expectedRole)
        XCTAssertGreaterThan(long.expectedRole, short.expectedRole)
        XCTAssertTrue(long.fit.contains(starter.name))
        try game.placeOnIR(starter.id)
        let ir = game.evaluation(of: candidate, for: club)
        XCTAssertEqual(ir, long)
        game.market?.reserves?.injured[club] = []
        let vacancy = game.evaluation(of: candidate, for: club)
        XCTAssertGreaterThan(vacancy.estimate, ir.estimate)
        XCTAssertTrue(vacancy.fit.contains("1 of 2"))
        game.week = 17
        var late = game
        var unavailable = starter
        unavailable.weeksOut = 4
        late.market?.reserves?.injured[club] = [unavailable]
        XCTAssertEqual(late.evaluation(of: candidate, for: club).expectedRole, vacancy.expectedRole)

    }

    func testCounterRemainsNegotiableAndSignsOnlyAfterARealOffer() throws {
        var game = Career(seed: 918)
        game.week = 2 // Isolate the agent's counter between league-wide upgrade reviews.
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

    private func youngReceiverMarket() -> (GameClub, Athlete, Valuation) {
        var random = RandomSource(seed: 812)
        var club = RosterFactory.club(id: 0, name: "Flint Hills", firstPlayerID: 1, random: &random)
        club.plan.offense = .spread
        for i in club.players.indices where [.qb, .ot, .og, .c].contains(club.players[i].position) {
            // A sound line, not a dominant one: in front of a dominant line every passer has all day (#321, #572).
            let level: Double = club.players[i].position == .qb ? 95 : 70
            club.players[i].skills = Skills(power: level, speed: 85, technique: level, awareness: level, hands: 80, stamina: 90)
        }
        for i in club.players.indices where club.players[i].position == .qb { club.players[i].style.vertical = 1 }
        var player = RosterFactory.athlete(id: 3_027_097, position: .wr, age: 26, level: 84, random: &random)
        player.style.vertical = 1
        let value = Valuation(estimate: 20_300, projectedGrade: 84, expectedRole: 1, fit: "", evidence: "")
        return (club, player, value)
    }

    func testYoungReceiverDeclinesMinimumButAcceptsDiscountedOneYearOffer() throws {
        let (club, player, value) = youngReceiverMarket()
        var random = RandomSource(seed: 27)
        var market = LeagueMarket(clubs: [club], random: &random)
        market.round = 4
        let ask = market.acceptanceTarget(for: value)
        let minimum = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        let bridge = try Deal(annual: 10_000, years: 1, guaranteed: 10_000, shape: .even)
        XCTAssertLessThan(Evaluation.appeal(of: minimum, to: player, club: club, value: value), ask)
        XCTAssertGreaterThan(Evaluation.appeal(of: bridge, to: player, club: club, value: value), ask)
    }

    func testGuaranteedPayExplainsAWinWhenBothQuarterbacksAlreadySupportTheMaximumFutureCredit() throws {
        let (club, player, value) = youngReceiverMarket()
        var alternative = club
        for i in alternative.players.indices where alternative.players[i].position == .qb {
            alternative.players[i].skills = Skills(power: 45, speed: 85, technique: 45, awareness: 45, hands: 80, stamina: 90)
        }
        let guaranteed = try Deal(annual: 7_000, years: 1, guaranteed: 7_000, shape: .even)
        let competing = try Deal(annual: 7_000, years: 1, guaranteed: 6_300, shape: .even)
        let here = Evaluation.assess(guaranteed, for: player, club: club, value: value)
        let there = Evaluation.assess(competing, for: player, club: alternative, value: value)
        let sameQuarterback = Evaluation.assess(guaranteed, for: player, club: alternative, value: value)
        XCTAssertGreaterThan(here.total, sameQuarterback.total)
        XCTAssertGreaterThan(sameQuarterback.total, there.total)
        XCTAssertEqual(here.nextContract, there.nextContract)
        XCTAssertEqual(here.signingReason(over: there, deal: guaranteed, other: competing),
                       "The $7.00M guarantee gave this offer its strongest advantage.")

        let smallerGuarantee = try Deal(annual: 7_000, years: 1, guaranteed: 6_800, shape: .even)
        let betterQuarterback = Evaluation.assess(smallerGuarantee, for: player, club: club, value: value)
        XCTAssertGreaterThan(betterQuarterback.total, sameQuarterback.total)
        XCTAssertTrue(betterQuarterback.signingReason(over: sameQuarterback, deal: smallerGuarantee, other: guaranteed)
            .contains("tipped the decision"))
    }

    func testSalaryExplainsTheDifferenceBetweenTwoEquallySupportedShortDeals() throws {
        let (club, player, value) = youngReceiverMarket()
        let higherPay = try Deal(annual: 7_000, years: 1, guaranteed: 6_300, shape: .even)
        let lowerPay = try Deal(annual: 6_800, years: 1, guaranteed: 6_300, shape: .even)
        let higher = Evaluation.assess(higherPay, for: player, club: club, value: value)
        let lower = Evaluation.assess(lowerPay, for: player, club: club, value: value)
        XCTAssertEqual(higher.nextContract, higher.pay)
        XCTAssertEqual(lower.nextContract, lower.pay)
        XCTAssertTrue(higher.signingReason(over: lower, deal: higherPay, other: lowerPay).contains("pay per season"))
    }

    func testReceivingOfferFollowsActualPassersIncludingTheBackupAndAnIRReturn() throws {
        var game = Career(seed: 918)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.week = 16
        let receiver = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr })
        let passers = game.clubs[club].depth(at: .qb)
        let qb = passers[0], backup = passers[1]
        let i = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == qb.id })
        func outlook(_ career: Career, releasing: Int? = nil) throws -> ReceivingOutlook {
            try XCTUnwrap(career.evaluation(of: receiver, for: club, releasing: releasing).receiving)
        }
        let healthy = try outlook(game)
        let replaced = try outlook(game, releasing: qb.id)
        XCTAssertEqual(healthy.quarterbacks, qb.name)
        XCTAssertEqual(replaced.quarterbacks, backup.name)
        game.clubs[club].players[i].weeksOut = 4
        XCTAssertEqual(try outlook(game), replaced)
        game.clubs[club].players[i].weeksOut = 2
        let shared = try outlook(game)
        XCTAssertEqual(shared.quarterbacks, "\(backup.name) (2 wk) → \(qb.name) (1 wk)")
        XCTAssertEqual(shared.deep, (2 * replaced.deep + healthy.deep) / 3, accuracy: 0.000001)
        try game.placeOnIR(qb.id)
        XCTAssertEqual(try outlook(game), shared)
        XCTAssertEqual(try outlook(game, releasing: backup.id).quarterbacks,
                       "\(passers[2].name) (2 wk) → \(qb.name) (1 wk)")
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertEqual(try outlook(reopened), shared)
        game.market?.phase = .camp
        game.campGamesPlayed = 1
        XCTAssertEqual(try outlook(game).quarterbacks, qb.name)
        game.campGamesPlayed = 2
        XCTAssertEqual(try outlook(game).quarterbacks, "\(backup.name) (1 wk) → \(qb.name) (17 wk)")
        var open = game.clubs[club]
        open.players.removeAll { $0.position == .qb }
        XCTAssertTrue(ReceivingOutlook(receiver, club: open).unsettled)
    }

    func testFirstReadForecastKeepsItsDenominatorAfterSigningAndReopening() throws {
        var game = Career(seed: 918)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .freeAgency
        let receiver = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr })
        let before = try XCTUnwrap(game.evaluation(of: receiver, for: club).receiving)
        for player in game.clubs[club].players {
            game.market?.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        }
        for team in game.clubs where team.id != club { game.market?.dead[team.id] = [LeagueMarket.standardCap] }
        let terms = try Deal(annual: 50_000, years: 1, guaranteed: 50_000, shape: .even)
        try game.makeOffer(to: receiver.id, deal: terms)
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[receiver.id]?.club, club)
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        let signed = try XCTUnwrap(reopened.clubs[club].players.first { $0.id == receiver.id })
        // Once he signs, the club knows his true skills (#239), so the forecast is its own exact one. It is the same
        // before and after the career is saved and reopened, and still counts every first read.
        let after = try XCTUnwrap(game.evaluation(of: try XCTUnwrap(game.clubs[club].players.first { $0.id == receiver.id }), for: club).receiving)
        XCTAssertEqual(reopened.evaluation(of: signed, for: club).receiving, after)
        XCTAssertEqual(game.staffSkills(of: signed, for: club), signed.skills)
        _ = before
        XCTAssertTrue(ReceivingOutlook.method.contains("Per 100 base plays"))
        XCTAssertTrue(ReceivingOutlook.method.contains("first read on every pass"))
    }

    func testExtensionUsesTheQuarterbackSignedForTheFirstNewSeason() throws {
        var game = Career(seed: 401)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.week = 16
        let receiver = game.clubs[club].depth(at: .wr)[0], qbs = game.clubs[club].depth(at: .qb)
        let one = try Deal(annual: 2_500, years: 1, guaranteed: 2_500, shape: .even)
        let two = try Deal(annual: 2_500, years: 2, guaranteed: 2_500, shape: .even)
        game.market?.contracts[receiver.id] = one
        game.market?.contracts[qbs[0].id] = one
        game.market?.contracts[qbs[1].id] = two
        let i = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == qbs[1].id })
        game.clubs[club].players[i].weeksOut = 4
        try game.placeOnIR(qbs[1].id)
        func projected() -> String? { game.evaluation(of: receiver, for: club, extensionMarket: game.market).receiving?.quarterbacks }
        XCTAssertEqual(projected(), qbs[1].name)
        XCTAssertEqual(game.evaluation(of: receiver, for: club).receiving?.quarterbacks, qbs[0].name)
        game.market?.extensions[qbs[0].id] = one
        XCTAssertEqual(projected(), qbs[0].name)
    }

    func testReceiverStylesDisagreeOnTheSameTwoQuarterbacksAndProtectionChangesTheJob() throws {
        let game = Career(seed: 6026)
        var downfield = game.clubs[0]
        let starter = try XCTUnwrap(downfield.players.firstIndex { $0.position == .qb })
        downfield.plan.offense = .spread
        downfield.players[starter].style.vertical = 0.95
        var timing = downfield
        timing.players[starter].style.vertical = 0.05
        var outside = downfield.depth(at: .wr)[0]
        outside.style.vertical = 0.95
        var inside = outside
        inside.style.vertical = 0.05
        let outsideDeep = ReceivingOutlook(outside, club: downfield)
        let outsideEarly = ReceivingOutlook(outside, club: timing)
        let insideDeep = ReceivingOutlook(inside, club: downfield)
        let insideEarly = ReceivingOutlook(inside, club: timing)
        XCTAssertGreaterThan(outsideDeep.deep, outsideEarly.deep)
        XCTAssertLessThan(outsideDeep.early, outsideEarly.early)
        XCTAssertGreaterThan(outsideDeep.support, outsideEarly.support)
        XCTAssertGreaterThan(insideEarly.support, insideDeep.support)

        let full = ReceivingOutlook(outside, club: downfield)
        var exposed = downfield
        for i in exposed.players.indices where [.og, .c].contains(exposed.players[i].position) {
            exposed.players[i].skills.power = 40
            exposed.players[i].skills.technique = 40
            exposed.players[i].skills.awareness = 40
        }
        let interior = ReceivingOutlook(outside, club: exposed)
        XCTAssertLessThan(interior.deep / full.deep, interior.early / full.early)
        XCTAssertLessThan(interior.deep, full.deep)
        for i in downfield.players.indices where [.ot, .og, .c].contains(downfield.players[i].position) {
            downfield.players[i].skills = Skills(power: 50, speed: 50, technique: 50, awareness: 50, hands: 50, stamina: 50)
        }
        let weak = ReceivingOutlook(outside, club: downfield)
        XCTAssertLessThan(weak.deep / full.deep, weak.early / full.early)
    }

    func testMoneyShapesAndReleaseGuarantees() throws {
        for (shape, owed) in [(SalaryShape.front, 0), (.even, 2_000), (.back, 4_000)] {
            var deal = try Deal(annual: 10_000, years: 3, guaranteed: 12_000, shape: shape)
            XCTAssertEqual(deal.salaries.reduce(0,+), 30_000)
            // The bonus (60% of the guarantee) stays owed for its whole term whatever the salary shape (#349).
            var bonusDeal = deal
            bonusDeal.payYear()
            XCTAssertEqual(bonusDeal.releaseCharges, [4_800, 0])
            // A saved deal without a bonus runs its guarantee against salary year by year.
            deal.proration = nil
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
