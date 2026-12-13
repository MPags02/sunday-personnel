import XCTest
@testable import PersonnelCore

/// #160: a rival that loses its coordinator to a head job weighs every affordable candidate.
final class RivalCoordinatorSearchTests: XCTestCase {
    /// A spring market where the GM can appoint a rival's coordinator, with a funded rival.
    private func market(seed: UInt64 = 160) throws -> (game: Career, club: Int, rival: Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        let rival = (club + 1) % game.clubs.count
        game.market?.phase = .retention
        game.staffOffice?.budgets[club] = 40_000
        game.staffOffice?.budgets[rival] = 40_000
        return (game, club, rival)
    }

    /// Replace the open pool for one role with the given coaches.
    private func pool(_ game: inout Career, _ role: StaffRole, _ coaches: [(attack: Attack?, defense: Coverage?, a: Int, t: Int, e: Int)]) -> [StaffMember] {
        var office = game.staffOffice!
        office.candidates.removeAll { $0.role == role }
        var added: [StaffMember] = []
        for spec in coaches {
            var random = RandomSource(seed: UInt64(office.nextID))
            var coach = StaffMember.generate(office.nextID, role, random: &random)
            office.nextID += 1
            coach.adaptation = spec.a; coach.teaching = spec.t; coach.evaluation = spec.e
            if let attack = spec.attack { coach.attack = attack }
            if let defense = spec.defense { coach.defense = defense }
            office.candidates.append(coach)
            added.append(coach)
        }
        game.staffOffice = office
        return added
    }

    func testARivalHiresTheStrongerCoachInItsInstalledDefenseOverTheCheapest() throws {
        var (game, club, rival) = try market()
        let installed = game.clubs[rival].plan.defense
        let other = Coverage.allCases.first { $0 != installed }!
        let picks = pool(&game, .defense, [(nil, other, 46, 46, 46), (nil, installed, 90, 85, 46)])
        let (cheap, strong) = (picks[0], picks[1])
        XCTAssertLessThan(cheap.salary(as: .defense), strong.salary(as: .defense))
        let coach = try XCTUnwrap(game.staffMember(.defense, club: rival))
        let route = StaffHireRoute.promotion(coach.id, from: rival)
        let preview = try XCTUnwrap(game.previewStaffHire(route))
        XCTAssertEqual(preview.replacement?.id, strong.id)
        XCTAssertTrue(preview.summary.contains { $0.contains(strong.name) && $0.contains(game.clubs[rival].name) })
        try game.appointHeadCoach(coach.id, from: rival)
        XCTAssertEqual(game.staffMember(.defense, club: rival)?.id, strong.id)
        XCTAssertEqual(game.clubs[rival].plan.defense, installed)
        XCTAssertLessThanOrEqual(try XCTUnwrap(game.staffOffice?.payroll(at: rival)), game.staffOffice!.budgets[rival])
        XCTAssertTrue(game.staffOffice!.candidates.contains { $0.id == cheap.id })
        XCTAssertEqual(game.staffMember(.head, club: club)?.id, coach.id)
    }

    func testTheSearchStaysWithinTheRivalsBudget() throws {
        var (game, _, rival) = try market()
        let installed = game.clubs[rival].plan.defense
        let other = Coverage.allCases.first { $0 != installed }!
        let picks = pool(&game, .defense, [(nil, other, 46, 46, 46), (nil, installed, 70, 66, 46), (nil, installed, 93, 93, 93)])
        let coach = try XCTUnwrap(game.staffMember(.defense, club: rival))
        var office = try XCTUnwrap(game.staffOffice)
        // Room for the middle coach but not the best.
        let room = picks[1].salary(as: .defense) + 10
        office.budgets[rival] = office.payroll(at: rival) - coach.salary + room
        game.staffOffice = office
        XCTAssertEqual(game.rivalSuccessor(replacing: coach, at: rival, in: office), picks[1].id)
        try game.appointHeadCoach(coach.id, from: rival)
        XCTAssertEqual(game.staffMember(.defense, club: rival)?.id, picks[1].id)
        XCTAssertLessThanOrEqual(game.staffOffice!.payroll(at: rival), game.staffOffice!.budgets[rival])
        // With no affordable candidate the old rule stands, and the promotion is blocked on the rival's budget.
        office.budgets[rival] = office.payroll(at: rival) - coach.salary
        game.staffOffice = office
        XCTAssertNil(game.rivalSuccessor(replacing: coach, at: rival, in: office))
    }

    func testTeachingBreaksAnEqualPriceTieWhileADefenseIsStillInstalling() throws {
        var (game, _, rival) = try market()
        let installed = game.clubs[rival].plan.defense
        let other = try XCTUnwrap(Coverage.allCases.first { $0 != installed })
        let picks = pool(&game, .defense, [(nil, other, 70, 50, 90), (nil, other, 70, 90, 50)])
        let (slower, faster) = (picks[0], picks[1])
        XCTAssertEqual(slower.salary(as: .defense), faster.salary(as: .defense))
        let incumbent = try XCTUnwrap(game.staffMember(.defense, club: rival))
        let office = try XCTUnwrap(game.staffOffice)
        let route = StaffHireRoute.promotion(incumbent.id, from: rival)

        func teachingAdvantage(in state: Career) -> Double {
            state.coordinatorOutlook(faster, as: .defense, at: rival, office: office, systemWork: [:])
                - state.coordinatorOutlook(slower, as: .defense, at: rival, office: office, systemWork: [:])
        }

        let springAdvantage = teachingAdvantage(in: game)
        XCTAssertGreaterThan(springAdvantage, 0)
        XCTAssertEqual(game.previewStaffHire(route)?.replacement?.id, faster.id)

        game.market?.phase = .camp
        game.campGamesPlayed = MedicalCalendar.exhibitions
        XCTAssertGreaterThan(teachingAdvantage(in: game), springAdvantage)

        game.clubs[rival].plan.defense = other
        game.clubs[rival].plan.defensiveFamiliarity = 1
        XCTAssertEqual(teachingAdvantage(in: game), 0, accuracy: 1e-9)
        XCTAssertEqual(game.previewStaffHire(route)?.replacement?.id, slower.id)
    }

    func testAHeadCoachWhoCallsTheOffenseKeepsTheSubordinateJobAtTheMinimum() throws {
        var (game, _, rival) = try market()
        let installed = game.clubs[rival].plan.offense
        let other = Attack.allCases.first { $0 != installed }!
        let picks = pool(&game, .offense, [(other, nil, 46, 46, 46), (installed, nil, 93, 93, 60)])
        let head = try XCTUnwrap(game.staffOffice?.staffs[rival].firstIndex { $0.role == .head })
        let coach = try XCTUnwrap(game.staffMember(.offense, club: rival))
        for calls in [true, false] {
            var trial = game
            trial.staffOffice?.staffs[rival][head].callsOffense = calls
            trial.refreshScheme(rival)
            let office = try XCTUnwrap(trial.staffOffice)
            let choice = trial.rivalSuccessor(replacing: coach, at: rival, in: office)
            XCTAssertEqual(choice, calls ? nil : picks[1].id)
            XCTAssertNil(trial.rivalSuccessor(replacing: coach, at: rival, in: office, headUndecided: true))
            let preview = try XCTUnwrap(trial.previewStaffHire(.promotion(coach.id, from: rival)))
            XCTAssertEqual(preview.replacement?.id, calls ? picks[0].id : picks[1].id)
        }
    }

    func testTheGMsOwnCoordinatorIsCoveredByTheCheapestCoachAsBefore() throws {
        var (game, club, _) = try market()
        let installed = game.clubs[club].plan.defense
        let other = Coverage.allCases.first { $0 != installed }!
        let picks = pool(&game, .defense, [(nil, other, 46, 46, 46), (nil, installed, 90, 90, 46)])
        let coach = try XCTUnwrap(game.staffMember(.defense, club: club))
        let office = try XCTUnwrap(game.staffOffice)
        XCTAssertNil(game.rivalSuccessor(replacing: coach, at: club, in: office))
        let preview = try XCTUnwrap(game.previewStaffHire(.promotion(coach.id, from: club)))
        XCTAssertEqual(preview.replacement?.id, picks[0].id)
        try game.promoteCoordinator(.defense)
        XCTAssertEqual(game.staffMember(.defense, club: club)?.id, picks[0].id)
    }

    func testReturningSystemWorkCountsOnlyPlayersUnderContractNextSeason() throws {
        var (game, _, rival) = try market()
        game.market?.phase = .review
        let season = game.year
        game.history = [SeasonFinish(year: season, champion: 0, runnerUp: 1, standings: Standings.table(game.schedule))]
        let offense = game.clubs[rival].players.filter { [.qb, .wr, .ot].contains($0.position) }.prefix(3).map(\.id)
        XCTAssertEqual(offense.count, 3)
        var archive: [Int: [PlayerSeason]] = [:]
        func line(_ snaps: [String: Int]) -> PlayerLine {
            var line = PlayerLine()
            line.snaps = snaps.values.reduce(0, +)
            line.schemeSnaps = snaps
            return line
        }
        // Two returning players and one whose contract ends. Each played 600 snaps here last season.
        archive[offense[0]] = [PlayerSeason(year: season - 1, club: 5, line: line(["offense/Wide zone": 900])),
                               PlayerSeason(year: season, club: rival, line: line(["offense/Quick game": 600]))]
        archive[offense[1]] = [PlayerSeason(year: season, club: rival, line: line(["offense/Quick game": 600]))]
        archive[offense[2]] = [PlayerSeason(year: season, club: rival, line: line(["offense/Quick game": 600]))]
        game.playerHistory = archive
        game.teamStatistics = [:]
        for (id, years) in zip(offense, [3, 2, 1]) {
            game.market?.contracts[id] = try Deal(annual: 1_000, years: years, guaranteed: 0, shape: .even)
        }
        game.market?.extensions[offense[2]] = nil
        let three = game.returningSystemWork(for: .offense, at: rival)
        XCTAssertEqual(three["offense/Quick game"] ?? 0, 1_200.0 / 3 / 1_800, accuracy: 1e-9)
        XCTAssertEqual(three["offense/Wide zone"] ?? 0, 900.0 / 3 / 1_800, accuracy: 1e-9)
        let one = game.returningSystemWork(for: .offense, at: rival, seasons: 1)
        XCTAssertEqual(one["offense/Quick game"] ?? 0, 1_200.0 / 1_800, accuracy: 1e-9)
        XCTAssertNil(one["offense/Wide zone"])
        XCTAssertTrue(game.returningSystemWork(for: .defense, at: rival).isEmpty)
        // After the league year turns over, a player with a year left returns.
        game.market?.phase = .freeAgency
        XCTAssertEqual(game.returningSystemWork(for: .offense, at: rival, seasons: 1)["offense/Quick game"] ?? 0,
                       1_800.0 / 1_800, accuracy: 1e-9)
    }

    func testOneCompletedSeasonScanCreditsBothUnitsAndRetiredPlayers() throws {
        var (game, user, rival) = try market()
        game.market?.phase = .review
        let year = game.year
        game.history = [SeasonFinish(year: year, champion: 0, runnerUp: 1, standings: Standings.table(game.schedule))]
        let returning = try XCTUnwrap(game.clubs[rival].players.first)
        game.market?.contracts[returning.id] = try Deal(annual: 1_000, years: 3, guaranteed: 0, shape: .even)

        var total = PlayerLine()
        total.schemeSnaps = ["offense/Quick game": 310, "defense/Split safety": 90]
        var here = PlayerLine()
        here.schemeSnaps = ["offense/Quick game": 100, "defense/Split safety": 50]
        var elsewhere = PlayerLine()
        elsewhere.schemeSnaps = ["offense/Quick game": 210, "defense/Split safety": 40]
        let split = PlayerSeason(year: year, club: user, line: total, splits: [rival: here, user: elsewhere])
        game.playerHistory = [returning.id: [split]]

        var old = PlayerLine()
        old.schemeSnaps = ["offense/Quick game": 200, "defense/Split safety": 25]
        game.historyArchive.filed[90_001] = try XCTUnwrap(FiledPlayerSeasons([PlayerSeason(year: year, club: rival, line: old)]))
        game.historyArchive.filed[90_002] = try XCTUnwrap(FiledPlayerSeasons([PlayerSeason(year: year - 1, club: rival, line: old)]))

        game.teamStatistics = nil
        XCTAssertEqual(game.coordinatorSeasonSnaps(in: year)[rival], [.offense: 100, .defense: 50])
        game.teamStatistics = [:]
        let counts = game.coordinatorSeasonSnaps(in: year)
        XCTAssertEqual(counts[rival], [.offense: 300, .defense: 75])
        XCTAssertEqual(counts[user], [.offense: 210, .defense: 40])
        XCTAssertEqual(game.coordinatorSeasonSnaps(in: year, at: rival), [rival: [.offense: 300, .defense: 75]])
        let cached = game.returningSystemWork(for: .offense, at: rival, lastSeasonUnitSnaps: counts[rival]?[.offense])
        XCTAssertEqual(cached["offense/Quick game"] ?? 0, 310.0 / 3 / 300, accuracy: 1e-9)
        XCTAssertEqual(cached, game.returningSystemWork(for: .offense, at: rival))
    }

    func testTheInstalledSystemFilmAndPriceSettleOtherwiseEqualCoaches() throws {
        var (game, _, rival) = try market()
        let head = try XCTUnwrap(game.staffOffice?.staffs[rival].firstIndex { $0.role == .head })
        game.staffOffice?.staffs[rival][head].callsOffense = false
        game.refreshScheme(rival)
        game.clubs[rival].plan.offensiveFamiliarity = 1
        game.staffOffice?.lastPracticeBeforeInstall = nil
        let coach = try XCTUnwrap(game.staffMember(.offense, club: rival))
        let installed = game.clubs[rival].plan.offense
        let others = Attack.allCases.filter { $0 != installed }
        // Same grades: the coach who keeps the installed system wins, though he has the later id.
        var picks = pool(&game, .offense, [(others[0], nil, 70, 70, 60), (installed, nil, 70, 70, 60)])
        var office = try XCTUnwrap(game.staffOffice)
        XCTAssertEqual(game.rivalSuccessor(replacing: coach, at: rival, in: office), picks[1].id)
        // Same grades, both new systems: the one the returning players have worked in wins.
        game.market?.phase = .review
        let season = game.year
        game.history = [SeasonFinish(year: season, champion: 0, runnerUp: 1, standings: Standings.table(game.schedule))]
        var line = PlayerLine()
        line.snaps = 900
        line.schemeSnaps = ["offense/" + others[1].rawValue: 900]
        let veteran = try XCTUnwrap(game.clubs[rival].players.first { $0.position == .ot })
        game.playerHistory = [veteran.id: [PlayerSeason(year: season, club: rival, line: line)]]
        game.teamStatistics = [:]
        game.market?.contracts[veteran.id] = try Deal(annual: 1_000, years: 3, guaranteed: 0, shape: .even)
        picks = pool(&game, .offense, [(others[0], nil, 70, 70, 60), (others[1], nil, 70, 70, 60)])
        office = try XCTUnwrap(game.staffOffice)
        XCTAssertEqual(game.rivalSuccessor(replacing: coach, at: rival, in: office), picks[1].id)
        // Same football outlook: the cheaper coach (lower evaluation grade, lower pay) wins.
        picks = pool(&game, .offense, [(installed, nil, 70, 70, 90), (installed, nil, 70, 70, 50)])
        office = try XCTUnwrap(game.staffOffice)
        XCTAssertLessThan(picks[1].salary(as: .offense), picks[0].salary(as: .offense))
        XCTAssertEqual(game.rivalSuccessor(replacing: coach, at: rival, in: office), picks[1].id)
        XCTAssertGreaterThan(game.coordinatorValue(picks[1], as: .offense, at: rival, office: office, systemWork: [:]),
                             game.coordinatorValue(picks[0], as: .offense, at: rival, office: office, systemWork: [:]))
    }

    func testASpringPromotionLetsTheRivalChooseItsSuccessor() throws {
        // Force one owner vacancy; every possible source club keeps the offense with its coordinator.
        var promoted = 0
        for draw in 0..<40 where promoted < 2 {
            var (game, club, _) = try market(seed: 1_600 + UInt64(draw))
            game.market?.phase = .review
            game.history = [SeasonFinish(year: game.year, champion: 0, runnerUp: 1, standings: Standings.table(game.schedule))]
            let ranked = Standings.ranked(Standings.table(game.schedule)).map(\.id)
            let open = try XCTUnwrap(ranked.last { $0 != club })
            for id in game.clubs.indices {
                game.staffOffice?.pressure[id] = id == open ? 99 : -99
                game.staffOffice?.budgets[id] = 40_000
                if id != club, let head = game.staffOffice?.staffs[id].firstIndex(where: { $0.role == .head }) {
                    game.staffOffice?.staffs[id][head].callsOffense = false
                }
            }
            // A cheap coach and a strong coach in every system, for both coordinator jobs.
            _ = pool(&game, .defense, [(nil, .disguise, 46, 46, 46)] + Coverage.allCases.map { (nil, $0, 93, 93, 46) })
            _ = pool(&game, .offense, [(.zone, nil, 46, 46, 46)] + Attack.allCases.map { ($0, nil, 93, 93, 46) })
            let before = game.staffOffice!.appointments?.count ?? 0
            game.reviewOffices()
            let spring = Array((game.staffOffice!.appointments ?? []).dropFirst(before))
            guard let head = spring.first(where: { $0.role == .head && $0.previousClub != nil }),
                  let source = head.previousClub, source != club else { continue }
            let successor = try XCTUnwrap(spring.first { $0.club == source && $0.role != .head })
            let hired = try XCTUnwrap(game.staffMember(successor.role, club: source))
            XCTAssertEqual(hired.id, successor.person)
            XCTAssertEqual(hired.adaptation, 93, "the rival chose the stronger coach over the cheapest")
            XCTAssertLessThanOrEqual(game.staffOffice!.payroll(at: source), game.staffOffice!.budgets[source])
            promoted += 1
        }
        XCTAssertGreaterThan(promoted, 0)
    }
}
