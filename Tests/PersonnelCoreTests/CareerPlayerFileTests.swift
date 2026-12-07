import XCTest
@testable import PersonnelCore

final class CareerPlayerFileTests: XCTestCase {
    func testFiledPlayerSeasonsKeepTheOriginalPlistAcrossPackingAndOlderMetadata() throws {
        struct LegacyFiledSeasons: Codable {
            let data: Data
            let firstYear, lastYear: Int
            let lastName: String?
            let lastNamedPosition: Position?
        }

        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let decoder = PropertyListDecoder()
        let seasons = (2020...2037).map { year -> PlayerSeason in
            var line = PlayerLine()
            line.snaps = 750 + year
            line.attempts = 425
            line.passYards = 3_250 + year
            let splits = Dictionary(uniqueKeysWithValues: (0..<8).map { ($0, line) })
            return PlayerSeason(year: year, club: year % 8, line: line, name: "Morgan Price",
                                position: .qb, grade: 78, splits: splits)
        }
        let raw = try encoder.encode(seasons)
        XCTAssertGreaterThanOrEqual(raw.count, 4_096)
        let filed = try XCTUnwrap(FiledPlayerSeasons(seasons))
        let stored = try decoder.decode(LegacyFiledSeasons.self, from: encoder.encode(filed))
        XCTAssertEqual(stored.data, raw)
        XCTAssertEqual(stored.firstYear, 2020)
        XCTAssertEqual(stored.lastYear, 2037)
        XCTAssertEqual(stored.lastName, "Morgan Price")
        XCTAssertEqual(stored.lastNamedPosition, .qb)
        XCTAssertEqual(filed.read(), seasons)

        let older = LegacyFiledSeasons(data: raw, firstYear: 2020, lastYear: 2037, lastName: nil, lastNamedPosition: nil)
        let restored = try decoder.decode(FiledPlayerSeasons.self, from: encoder.encode(older))
        XCTAssertEqual(restored, filed)
        XCTAssertTrue(restored.contains(2020))
        XCTAssertFalse(restored.contains(2038))
        XCTAssertNil(restored.lastName)
        XCTAssertNil(restored.lastNamedPosition)
        let reencoded = try decoder.decode(LegacyFiledSeasons.self, from: encoder.encode(restored))
        XCTAssertEqual(reencoded.data, raw)
        XCTAssertNil(reencoded.lastName)
        XCTAssertNil(reencoded.lastNamedPosition)
    }

    func testFiledDefensiveLineRolesUseTheirOwnRecordedRushAndRunOutcomes() throws {
        var career = Career(seed: 69347)
        try career.acceptJob(XCTUnwrap(career.openings.first))
        career.year = 2027
        career.week = 9
        let edge = try XCTUnwrap(career.draft?.board.first { $0.athlete.name == "Malachi Collins" })
        let tackle = try XCTUnwrap(career.draft?.board.first { $0.athlete.position == .dt })
        for var player in [edge, tackle] {
            player.boardRole = "Run defender"
            player.collegeClassYear = 2027
            var line = PlayerLine()
            line.snaps = 40
            line.specialSnaps = 4
            line.runContacts = RunContactLine(contacts: 8, stops: 5)
            line.pressures = 2
            var reference = PressureReference(deep: false, helped: false, manPressure: false, pressured: true)
            let clean = PressureReference(deep: true, helped: false, manPressure: true, pressured: false)
            reference = clean.combined(with: clean.combined(with: reference))
            var credited = RushPressureSample()
            for joined in [false, true, false] { credited.record(rushing: true, additional: joined) }
            var film = FilmCounts()
            film.rushingReference = reference
            film.rushPressureSample = credited
            film.rushOpportunities = 3
            line.film = film
            career.statistics[player.id] = line
            XCTAssertEqual(career.rookieRoleCheck(for: player), "Rookie season through Week 8 · 5/8 first-contact stops against the run")
            player.selectionProjection = DraftRoleProjection(year: 2027, low: 74, high: 90, role: "Pass rusher")
            XCTAssertEqual(career.rookieRoleCheck(for: player), "Rookie season through Week 8 · 2 pressures on 3 charted rushes")
            line.film?.rushOpportunities = 5
            XCTAssertEqual(player.professionalRoleSample(in: line), "Pass rusher · 1 first pressure on 3 charted rushes")
            line.film?.rushPressureSample = nil
            XCTAssertEqual(player.professionalRoleSample(in: line), "Pass rusher · 1 first pressure on 3 charted rushes")
            line.film?.rushingReference = nil
            XCTAssertEqual(player.professionalRoleSample(in: line), "Pass rusher · 5 charted rushes · Outcomes by matchup uncharted")
            line.film = nil
            XCTAssertEqual(player.professionalRoleSample(in: line), "Pass rusher · 2 pressures · Rush outcomes by matchup uncharted")
        }
    }

    func testDefensiveLineRoleSeparatesKnownExposureUnchartedHistoryAndSpecialTeams() throws {
        var career = Career(seed: 69347)
        try career.acceptJob(XCTUnwrap(career.openings.first))
        var player = try XCTUnwrap(career.draft?.board.first { $0.athlete.position == .dt })
        var line = PlayerLine()
        player.boardRole = "Run defender"
        XCTAssertNil(player.professionalRoleSample(in: line))
        line.snaps = 21
        line.specialSnaps = 21
        XCTAssertEqual(player.professionalRoleSample(in: line), "Run defender · No defensive snaps")
        player.boardRole = "Pass rusher"
        XCTAssertEqual(player.professionalRoleSample(in: line), "Pass rusher · No defensive snaps")
        line.specialSnaps = nil
        XCTAssertEqual(player.professionalRoleSample(in: line), "Pass rusher · Individual rush outcomes uncharted")
        player.boardRole = "Run defender"
        XCTAssertEqual(player.professionalRoleSample(in: line), "Run defender · Individual run contacts uncharted")
        line.film = FilmCounts()
        var duties = ProAssignments()
        duties.runsFaced = 9
        line.film?.assignments = duties
        XCTAssertEqual(player.professionalRoleSample(in: line), "Run defender · 9 runs faced · No individual first contact recorded")
        line.runContacts = RunContactLine(contacts: 1, stops: 0)
        XCTAssertEqual(player.professionalRoleSample(in: line), "Run defender · 0/1 first-contact stops against the run")
    }

    func testRookieRunningRoleSeparatesReturnsFromUnchartedAndSmallOffensiveSamples() throws {
        var career = Career(seed: 69347)
        try career.acceptJob(XCTUnwrap(career.openings.first))
        var runner = try XCTUnwrap(career.draft?.board.first { $0.athlete.name == "André Pierce" })
        runner.collegeClassYear = 2027
        runner.boardRole = "Power runner"
        career.year = 2027
        career.week = 9
        var line = PlayerLine()
        line.snaps = 44
        line.specialSnaps = 41
        line.returns = 10
        line.returnYards = 200
        career.statistics[runner.id] = line
        XCTAssertEqual(career.rookieRoleCheck(for: runner), "Rookie season through Week 8 · No carries on 3 offensive snaps")
        XCTAssertNotNil(line.specialTeamsReturnSummary)
        line.specialSnaps = 44
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Power runner · No offensive snaps")
        line.specialSnaps = nil
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Power runner · No carries")
        line.rushes = 2
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Power runner · 2 carries · Run scheme uncharted")
        var assignments = ProAssignments()
        assignments.carries = 1
        line.film = FilmCounts()
        line.film?.assignments = assignments
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Power runner · 1/1 charted carry outside wide zone · 1 other carry uncharted")
    }

    func testCareerProtectionUsesKnownSetsOnceAcrossTheLiveYearAndTrades() throws {
        var game = Career(seed: 95351)
        let tackle = try XCTUnwrap(game.clubs[0].players.first { $0.position == .ot })
        let receiver = try XCTUnwrap(game.clubs[0].players.first { $0.position == .wr })
        let id = tackle.id
        func blocks(_ total: Int, charged: Int) -> PlayerLine {
            var line = PlayerLine(), film = FilmCounts(), sample = SackProtection()
            for index in 0..<total { sample.record(sack: index < charged) }
            film.passBlocks = total
            film.sackProtection = sample
            line.film = film
            line.snaps = total
            return line
        }
        let first = blocks(20, charged: 1), second = blocks(15, charged: 2)
        var traded = first
        traded.add(second)
        let lastYear = PlayerSeason(year: game.year - 1, club: 1, line: traded, splits: [0: first, 1: second])
        game.playerHistory = [id: [lastYear]]
        game.statistics[id] = blocks(12, charged: 0)
        XCTAssertEqual(game.careerProtectionHeadline(for: tackle), "Career regular season · 3 sacks allowed · 47 charted pass blocks")
        let filed = PlayerSeason(year: game.year, club: 1, line: game.statistics[id]!)
        game.playerHistory?[id]?.append(filed)
        XCTAssertEqual(game.careerProtectionHeadline(for: tackle), "Career regular season · 3 sacks allowed · 47 charted pass blocks")
        XCTAssertNil(game.careerProtectionHeadline(for: receiver))
    }

    func testCareerProtectionSeparatesLegacyUnchartedBlocksAndSpecialTeamsOnlySnaps() throws {
        var game = Career(seed: 95351)
        let guardPlayer = try XCTUnwrap(game.clubs[0].players.first { $0.position == .og })
        let id = guardPlayer.id
        var line = PlayerLine()
        line.snaps = 12
        line.specialSnaps = 12
        game.statistics[id] = line
        XCTAssertNil(game.careerProtectionHeadline(for: guardPlayer))
        line.specialSnaps = 2
        game.playerHistory = [id: [PlayerSeason(year: game.year - 2, club: 0, line: line)]]
        XCTAssertEqual(game.careerProtectionHeadline(for: guardPlayer), "Career regular season · Sacks allowed uncharted")
        var old = FilmCounts()
        old.passBlocks = 7
        line.film = old
        let filed = PlayerSeason(year: game.year - 1, club: 0, line: line)
        game.playerHistory?[id]?.append(filed)
        var sample = SackProtection()
        sample.record(sack: false)
        var current = FilmCounts()
        current.sackProtection = sample
        current.passBlocks = 1
        line.film = current
        game.statistics[id] = line
        XCTAssertEqual(game.careerProtectionHeadline(for: guardPlayer),
                       "Career regular season · 0 sacks allowed · 1 charted pass block · 7 uncharted · Some snaps lack blocking film")
    }
    func testFiledPassProtectionUsesChargedOutcomesAndKeepsOlderSackOrPressureCoverageDistinct() throws {
        var game = Career(seed: 84681)
        try game.acceptJob(game.openings[0])
        var guardPlayer = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .og })
        guardPlayer.boardRole = "Pass protector"
        var line = PlayerLine()
        line.snaps = 64
        line.specialSnaps = 64
        XCTAssertEqual(guardPlayer.professionalRoleSample(in: line), "Pass protector · No offensive snaps")
        line.specialSnaps = nil
        XCTAssertEqual(line.rookieProtectionEvidence, "Individual pass-block results uncharted")
        line.linePassSnaps = 40
        XCTAssertEqual(line.rookieProtectionEvidence, "No individual matchup charted on 40 pass-blocking snaps")
        var film = FilmCounts()
        film.passBlocks = 3
        film.pressuresAllowed = 2
        line.film = film
        XCTAssertEqual(line.rookieProtectionEvidence, "Sacks allowed uncharted · 3 pass blocks")
        var sacks = SackProtection()
        sacks.record(sack: false)
        line.film?.sackProtection = sacks
        XCTAssertEqual(line.rookieProtectionEvidence, "0 sacks allowed · 1 charted pass block · 2 uncharted")
        sacks.record(sack: true)
        sacks.record(sack: false)
        line.film?.sackProtection = sacks
        var pressure = RushPressureSample()
        pressure.record(rushing: false, additional: true)
        line.film?.rushPressureSample = pressure
        XCTAssertEqual(line.rookieProtectionEvidence, "1 sack allowed · 1 first pressure on 3 charted matchups")
        pressure.record(rushing: false, additional: false)
        pressure.record(rushing: false, additional: false)
        line.film?.rushPressureSample = pressure
        XCTAssertEqual(guardPlayer.professionalRoleSample(in: line), "Pass protector · 1 sack allowed · 2 pressures on 3 charted matchups")
    }

    func testReceivingTightEndComparisonSeparatesOpenWindowsFromOutletTargets() throws {
        var game = Career(seed: 69218)
        try game.acceptJob(game.openings[1])
        var end = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .te })
        let role = "Receiving tight end"
        end.collegeClassYear = 2027
        end.selectionProjection = DraftRoleProjection(year: 2027, low: 68, high: 84, role: role, takeaway: "Can he finish outlet catches?")
        let stored = try PropertyListEncoder().encode(end)
        end = try PropertyListDecoder().decode(Prospect.self, from: stored)
        XCTAssertEqual(game.draftReportHeadline(for: end), ["2027 draft · Receiving tight end", "Can he finish outlet catches?"])
        game.year = 2027
        game.week = 4
        XCTAssertEqual(game.rookieRoleCheck(for: end), "Rookie season through Week 3 · No regular-season snaps")
        var line = PlayerLine()
        line.snaps = 70
        line.targets = 18
        line.catches = 11
        game.statistics[end.id] = line
        XCTAssertEqual(game.rookieRoleCheck(for: end), "Rookie season through Week 3 · Outlet targets uncharted · 11/18 caught on all routes")
        var second = PlayerLine()
        second.snaps = 12
        second.targets = 4
        second.catches = 3
        second.film = FilmCounts()
        second.film?.outletTargets = ReceiverOutletSample(chartedTargets: 4, outlets: 2, catches: 1)
        line.add(second)
        game.statistics[end.id] = line
        XCTAssertEqual(game.rookieRoleCheck(for: end), "Rookie season through Week 3 · 1/2 outlet passes caught in 4 charted targets · 18 other targets uncharted")
        var route = PlayerLine()
        route.snaps = 885
        route.specialSnaps = 128
        route.targets = 88
        route.catches = 63
        route.film = FilmCounts()
        route.film?.firstReads = 104
        route.film?.wonWindow = 76
        route.film?.assignments = ProAssignments()
        route.film?.assignments?.secondRoutes = SecondRouteWork(reads: 2, openings: 0, targets: 2, catches: 1)
        route.film?.outletTargets = ReceiverOutletSample(chartedTargets: 88, outlets: 0, catches: 0)
        XCTAssertEqual(end.professionalRoleSample(in: route), "Open in time on 76/106 charted reads · No outlet targets")
        route.film?.outletTargets = nil
        XCTAssertEqual(end.professionalRoleSample(in: route), "Open in time on 76/106 charted reads · Outlet targets uncharted")
        route.film?.firstReads = 0
        route.film?.wonWindow = 0
        route.film?.assignments?.secondRoutes = SecondRouteWork(reads: 1, openings: 1)
        route.targets = 0
        route.catches = 0
        XCTAssertEqual(end.professionalRoleSample(in: route), "Open in time on 1/1 charted read · No targets")
        route.film = nil
        route.specialSnaps = route.snaps
        XCTAssertEqual(end.professionalRoleSample(in: route), "No offensive snaps")
        end.selectionProjection?.takeaway = nil
        XCTAssertEqual(game.draftReportHeadline(for: end).first, end.selectionProjection?.summary)
    }

    func testCoverageProjectionDistinguishesOnlyReturningFromMissingCoverageFilm() throws {
        var game = Career(seed: 76381)
        try game.acceptJob(game.openings[0])
        var corner = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .cb })
        corner.collegeClassYear = 2027
        corner.boardRole = "Man coverage"
        corner.selectionProjection = DraftRoleProjection(year: 2027, low: 71, high: 87, role: "Zone coverage")
        game.year = 2027
        game.week = 4
        var line = PlayerLine()
        line.snaps = 30
        line.specialSnaps = 30
        line.returns = 10
        line.returnYards = 142
        game.statistics[corner.id] = line
        XCTAssertEqual(game.rookieRoleCheck(for: corner), "Rookie season through Week 3 · No defensive snaps")
        XCTAssertNotNil(line.specialTeamsReturnSummary)
        line.specialSnaps = nil
        game.statistics[corner.id] = line
        XCTAssertEqual(game.rookieRoleCheck(for: corner), "Rookie season through Week 3 · No first-read coverage charted")
        var assignments = ProAssignments()
        assignments.manReads = 7
        assignments.zoneReads = 19
        line.film = FilmCounts()
        line.film?.assignments = assignments
        game.statistics[corner.id] = line
        XCTAssertEqual(game.rookieRoleCheck(for: corner), "Rookie season through Week 3 · 19/26 charted first reads in zone")
        corner.selectionProjection = nil
        XCTAssertEqual(game.rookieRoleCheck(for: corner), "Rookie season through Week 3 · 7/26 charted first reads in man")
    }

    func testFiledRoleComparedWithChartedWorkForDraftedAndUndraftedPlayers() throws {
        var game = Career(seed: 523965)
        try game.acceptJob(22)
        var runner = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .rb })
        var line = PlayerLine()
        var duties = ProAssignments()
        duties.carries = 20
        line.film = FilmCounts()
        line.film?.assignments = duties
        runner.boardRole = "Zone runner"
        XCTAssertEqual(runner.filedBoardRole, "Our board role · Zone runner")
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Zone runner · 0/20 charted carries in wide zone")
        runner.selectionProjection = DraftRoleProjection(year: 2027, low: 54, high: 68, role: "Zone runner")
        runner.boardRole = "Power runner"
        XCTAssertNil(runner.filedBoardRole)
        line.film?.assignments?.wideZone = 17
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Zone runner · 17/20 charted carries in wide zone")
        line.film?.assignments?.blocks = 2
        XCTAssertNil(runner.professionalRoleSample(in: line))
        line.film = nil
        line.rushes = 20
        XCTAssertEqual(runner.professionalRoleSample(in: line), "Zone runner · 20 carries · Run scheme uncharted")

        var receiver = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .wr })
        receiver.boardRole = "Field stretcher"
        var depth = ReceivingDepth()
        depth.record(airYards: 20, caught: false)
        depth.record(airYards: 19, caught: true)
        line.film = FilmCounts()
        line.film?.receivingDepth = depth
        line.targets = 5
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "Field stretcher · 20+ air yards · 0 catches on 1 target (2 charted, 3 uncharted)")
        receiver.boardRole = "Possession receiver"
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "Possession receiver · Under 20 air yards · 1 catch on 1 target (2 charted, 3 uncharted)")
        line.targets = 2
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "Possession receiver · Under 20 air yards · 1 catch on 1 target (2 total)")
        var vertical = ReceivingDepth()
        vertical.record(airYards: 24, caught: true)
        line.film?.receivingDepth = vertical
        line.targets = 1
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "Possession receiver · Under 20 air yards · No targets (1 total)")
        line.film?.receivingDepth = nil
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "Target depth uncharted · 1 target")
        line.targets = 0
        line.snaps = 41
        line.film?.firstReads = 3
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "No receiving targets · 41 total snaps")
        line.specialSnaps = 40
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "No receiving targets on 1 offensive snap")
        line.specialSnaps = 41
        XCTAssertEqual(receiver.professionalRoleSample(in: line), "No offensive snaps · 41 on special teams")
    }

    func testRunFitReviewsCiteThePlayersOwnContactAndKeepOtherClubObservationsPrivate() throws {
        var game = Career(seed: 95614)
        try game.acceptJob(game.openings[0])
        var prospect = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .lb })
        prospect.boardRole = PlayerRole.runFit.name
        let coach = DevelopmentReview(club: 2, coach: "Coach", role: PlayerRole.runFit.name,
                                      practiceSquad: false, recovering: false, gain: .awareness, loss: nil, clubReps: 50)
        var line = PlayerLine()
        line.snaps = 60
        line.specialSnaps = 10
        var work = ProAssignments()
        work.runsFaced = 24
        line.film = FilmCounts()
        line.film?.coverageReads = 3
        line.film?.assignments = work
        var season = PlayerSeason(year: 2027, club: 2, line: line, development: coach)
        XCTAssertEqual(coach.findings(for: season, at: .lb, observer: 1), ["No first contacts recorded against the run · 50 defensive snaps"])
        XCTAssertFalse(coach.findings(for: season, at: .lb, observer: 1).joined().contains("Improved"))
        line.runContacts = RunContactLine(contacts: 6, stops: 4)
        season = PlayerSeason(year: 2027, club: 2, line: line, development: coach)
        let contact = "4/6 first-contact stops against the run"
        XCTAssertEqual(coach.findings(for: season, at: .lb, observer: 1), [contact])
        XCTAssertTrue(coach.evidence(for: season, at: .lb, observer: 2).contains(contact))
        XCTAssertEqual(prospect.professionalRoleSample(in: line), "Run-fit linebacker · " + contact)
        XCTAssertNil(prospect.professionalRoleSample(in: season))
        let coverage = DevelopmentReview(club: 2, coach: "Coach", role: "Man coverage",
                                         practiceSquad: false, recovering: false, gain: nil, loss: nil, clubReps: 50)
        season.development = coverage
        XCTAssertEqual(coverage.findings(for: season, at: .lb, observer: 1), ["3 charted coverage assignments on season film."])
        XCTAssertEqual(prospect.professionalRoleSample(in: season), "Run-fit linebacker · " + contact)
        line.runContacts = nil
        line.specialSnaps = 60
        XCTAssertEqual(prospect.professionalRoleSample(in: line), "Run-fit linebacker · No defensive snaps")
    }
    func testMovementBlockerReviewUsesActualRunAssignmentsAndLeavesMixedWideZoneTotalsUnallocated() {
        var line = PlayerLine()
        line.snaps = 35
        line.specialSnaps = 2
        XCTAssertEqual(line.movementBlockingEvidence, "Run-blocking assignments uncharted")
        var work = ProAssignments()
        work.blocks = 15
        work.wideZone = 7
        var film = FilmCounts()
        film.assignments = work
        line.film = film
        let coach = DevelopmentReview(club: 2, coach: "Coach", role: "Movement blocker", practiceSquad: false,
                                      recovering: false, gain: nil, loss: nil, clubReps: 33)
        let season = PlayerSeason(year: 2027, club: 2, line: line, development: coach)
        let fact = "15 run-blocking snaps (7 wide zone)"
        XCTAssertEqual(coach.findings(for: season, at: .og, observer: 1), [fact])
        XCTAssertEqual(coach.notes(for: season, at: .og, observer: 1).filter { $0 == fact }.count, 1)
        XCTAssertEqual(coach.notes(for: season, at: .og, observer: 2).filter { $0 == fact }.count, 1)
        work.runsFaced = 2
        line.film?.assignments = work
        XCTAssertEqual(line.movementBlockingEvidence, "15 run-blocking snaps")
        line.film = nil
        line.specialSnaps = line.snaps
        XCTAssertEqual(line.movementBlockingEvidence, "No offensive snaps")
    }

    func testPlayerSeasonCardReusesFiledStatsAndLeavesLiveStatsAheadOfHistory() throws {
        var game = Career(seed: 95351)
        let player = try XCTUnwrap(game.clubs[0].players.first { $0.position == .wr })
        let year = game.year
        let id = player.id
        game.clubs[0].players.removeAll { $0.id == id }
        game.retirees = [RetiredPlayer(athlete: player, clubID: 1, year: year - 1)]
        game.statistics[id] = nil

        var first = PlayerLine(), second = PlayerLine()
        first.snaps = 270
        first.receivingYards = 320
        second.snaps = 120
        second.receivingYards = 140
        var regularSeason = first
        regularSeason.add(second)
        game.playerHistory = [id: [
            PlayerSeason(year: year - 1, club: 1, line: regularSeason, name: player.name, position: .wr,
                         splits: [0: first, 1: second])
        ]]
        game.fileRetiredPlayerHistories()
        XCTAssertEqual(game.historyArchive.filed.keys.sorted(), [id])
        let seasons = game.priorSeasons(id)
        let archived = try XCTUnwrap(game.latestStatSeason(for: id, history: seasons))
        XCTAssertEqual(archived.year, year - 1)
        XCTAssertEqual(archived.line, regularSeason)
        let splits = game.statClubSplits(for: id, year: archived.year, at: .wr, history: seasons)
        XCTAssertEqual(splits, game.statClubSplits(for: id, year: archived.year, at: .wr))
        XCTAssertEqual(splits, [game.clubs[0].name + " · " + first.headlineWithSnaps(at: .wr),
                                game.clubs[1].name + " · " + second.headlineWithSnaps(at: .wr)])

        game.statistics[id] = regularSeason
        game.teamStatistics = [1: [id: first], 2: [id: second]]
        var reads = 0
        func loadHistory() -> [PlayerSeason] {
            reads += 1
            return seasons
        }
        let live = try XCTUnwrap(game.latestStatSeason(for: id, history: loadHistory()))
        XCTAssertEqual(live.year, year)
        XCTAssertEqual(live.line, regularSeason)
        let liveSplits = game.statClubSplits(for: id, year: year, at: .wr, history: loadHistory())
        XCTAssertEqual(liveSplits, [game.clubs[1].name + " · " + first.headlineWithSnaps(at: .wr),
                                    game.clubs[2].name + " · " + second.headlineWithSnaps(at: .wr)])
        XCTAssertEqual(reads, 0)
    }

    func testDirectoryKeepsOrdinaryPlayersAndUnknownLastClub() throws {
        var game = Career(seed: 523965)
        let first = try XCTUnwrap(game.clubs[1].players.first)
        let second = try XCTUnwrap(game.clubs[0].players.first)
        game.retirees = [RetiredPlayer(athlete: first, clubID: 1, year: 2027),
                         RetiredPlayer(athlete: second, clubID: -1, year: 2028)]
        let directory = game.retirementDirectory
        XCTAssertEqual(directory.map(\.id), [second.id, first.id])
        XCTAssertEqual(game.retirementClub(directory[0]), "Club unrecorded")
        XCTAssertEqual(game.retirementClub(directory[1]), game.clubs[1].name)
    }
}
