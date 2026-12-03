import XCTest
@testable import PersonnelCore

/// #133: rivals review their offensive and defensive coordinators each spring.
final class CoordinatorReviewTests: XCTestCase {
    func testTwoSeasonsInTheJobBelowThePersonnelOnAverageShopTheJob() {
        XCTAssertFalse(CoordinatorReview.shopsTheJob([]))
        XCTAssertFalse(CoordinatorReview.shopsTheJob([-0.5]))
        XCTAssertTrue(CoordinatorReview.shopsTheJob([-0.1, -0.1]))
        XCTAssertTrue(CoordinatorReview.shopsTheJob([0.2, -0.3]))
        XCTAssertFalse(CoordinatorReview.shopsTheJob([0.3, -0.2]))
        XCTAssertFalse(CoordinatorReview.shopsTheJob([0.1, -0.1]))
        XCTAssertTrue(CoordinatorReview.shopsTheJob([0.1, -0.2, -0.1]))
        XCTAssertEqual(CoordinatorReview.shortfall([0.1, -0.4]), 0.15, accuracy: 1e-12)
        XCTAssertEqual(CoordinatorReview.shortfall([0.3, -0.1]), 0)
        XCTAssertEqual(CoordinatorReview.shortfall([]), 0)
    }

    func testStandingCountsTiesAsHalf() {
        XCTAssertEqual(Career.standing(of: 0, in: [0: 3, 1: 1, 2: 2]), 1)
        XCTAssertEqual(Career.standing(of: 1, in: [0: 3, 1: 1, 2: 2]), 0)
        XCTAssertEqual(Career.standing(of: 2, in: [0: 3, 1: 1, 2: 2]), 0.5)
        XCTAssertEqual(Career.standing(of: 0, in: [0: 2, 1: 2]), 0.5)
        XCTAssertNil(Career.standing(of: 0, in: [0: 2]))
    }

    /// A spring after one season, at the review step, with funded staffs.
    private func spring(seed: UInt64 = 133) throws -> (game: Career, club: Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.history = [SeasonFinish(year: game.year, champion: 0, runnerUp: 1, standings: Standings.table(game.schedule))]
        game.market?.phase = .review
        for id in game.clubs.indices { game.staffOffice?.budgets[id] = 40_000 }
        return (game, club)
    }

    private func setPool(_ game: inout Career, _ role: StaffRole, _ specs: [(Coverage, Int)]) -> [StaffMember] {
        var office = game.staffOffice!
        office.candidates.removeAll { $0.role == role }
        var added: [StaffMember] = []
        for (system, grade) in specs {
            var random = RandomSource(seed: UInt64(office.nextID))
            var coach = StaffMember.generate(office.nextID, role, random: &random)
            office.nextID += 1
            coach.defense = system; coach.adaptation = grade; coach.teaching = grade; coach.evaluation = 60
            office.candidates.append(coach)
            added.append(coach)
        }
        game.staffOffice = office
        return added
    }

    func testANewHeadCoachReplacesAnInheritedCoordinatorOnlyForABetterAffordableCoach() throws {
        var (game, club) = try spring()
        let rival = (club + 1) % 32
        let installed = game.clubs[rival].plan.defense
        let sitting = try XCTUnwrap(game.staffMember(.defense, club: rival))
        game.staffOffice?.candidates.removeAll { $0.role == .offense }
        // Weaker or new-system candidates do not beat the sitting coordinator's installed system.
        _ = setPool(&game, .defense, [(installed, max(46, sitting.adaptation - 10))])
        var front = try XCTUnwrap(game.staffOffice)
        XCTAssertTrue(game.reviewCoordinators(&front, newHeads: [rival], year: game.year).isEmpty)
        XCTAssertEqual(front.staffs[rival].first { $0.role == .defense }?.id, sitting.id)
        // A clearly stronger coach in the same system is hired; the incumbent joins the pool.
        let strong = setPool(&game, .defense, [(installed, 95)])[0]
        front = try XCTUnwrap(game.staffOffice)
        let changed = game.reviewCoordinators(&front, newHeads: [rival], year: game.year)
        XCTAssertEqual(changed, [rival])
        XCTAssertEqual(front.staffs[rival].first { $0.role == .defense }?.id, strong.id)
        XCTAssertTrue(front.candidates.contains { $0.id == sitting.id })
        XCTAssertLessThanOrEqual(front.payroll(at: rival), front.budgets[rival])
        XCTAssertTrue(front.appointments?.contains { $0.club == rival && $0.person == strong.id && $0.year == game.year } == true)
        // Without a new head and with one season in the job, the same club keeps its coordinator.
        front = try XCTUnwrap(game.staffOffice)
        XCTAssertTrue(game.reviewCoordinators(&front, newHeads: [], year: game.year).isEmpty)
        // An unaffordable coach is never hired.
        front = try XCTUnwrap(game.staffOffice)
        front.budgets[rival] = front.payroll(at: rival)
        game.staffOffice = front
        XCTAssertTrue(game.reviewCoordinators(&front, newHeads: [rival], year: game.year).isEmpty)
    }

    func testTheGMsStaffIsNeverReviewedAndACallingHeadsCoordinatorOnlyOnPrice() throws {
        var (game, club) = try spring()
        let rival = (club + 1) % 32
        _ = setPool(&game, .defense, Coverage.allCases.map { ($0, 95) })
        var office = try XCTUnwrap(game.staffOffice)
        office.candidates.removeAll { $0.role == .offense }
        for attack in Attack.allCases {
            var random = RandomSource(seed: UInt64(office.nextID))
            var coach = StaffMember.generate(office.nextID, .offense, random: &random)
            office.nextID += 1
            coach.attack = attack; coach.adaptation = 95; coach.teaching = 95
            office.candidates.append(coach)
        }
        let head = try XCTUnwrap(office.staffs[rival].firstIndex { $0.role == .head })
        office.staffs[rival][head].callsOffense = true
        game.staffOffice = office
        let before = office
        var front = office
        let changed = game.reviewCoordinators(&front, newHeads: [club, rival], year: game.year)
        XCTAssertFalse(changed.contains(club))
        XCTAssertEqual(front.staffs[club], before.staffs[club])
        // Under a head coach who calls the offense, a new head weighs only price: never a dearer coordinator.
        let oc = try XCTUnwrap(front.staffs[rival].first { $0.role == .offense })
        XCTAssertLessThanOrEqual(oc.salary, try XCTUnwrap(before.staffs[rival].first { $0.role == .offense }).salary)
        XCTAssertEqual(front.staffs[rival].first { $0.role == .special }, before.staffs[rival].first { $0.role == .special })
        XCTAssertNotEqual(front.staffs[rival].first { $0.role == .defense }?.id, before.staffs[rival].first { $0.role == .defense }?.id)
    }

    func testAUnitIsJudgedAgainstItsPersonnelAsTheClubReadsIt() throws {
        var (game, club) = try spring()
        let rival = (club + 1) % 32
        let season = game.year
        var archive: [Int: [PlayerSeason]] = [:]
        for team in game.clubs {
            for player in team.players where StaffRole.defense.unitPositions.contains(player.position) {
                var line = PlayerLine()
                line.snaps = 500
                archive[player.id] = [PlayerSeason(year: season, club: team.id, line: line, position: player.position)]
            }
        }
        game.playerHistory = archive
        game.teamStatistics = [:]
        // The rival allowed the fewest points in the league.
        var table = Standings.table(game.schedule)
        for i in table.indices {
            table[i].wins = 8; table[i].losses = 9
            table[i].pointsAgainst = table[i].id == rival ? 200 : 300 + table[i].id
        }
        game.history = [SeasonFinish(year: season, champion: 0, runnerUp: 1, standings: table)]
        var film: [Int: [(player: Athlete, club: Int, snaps: Double)]] = [:]
        let people = game.currentPersonnel()
        let result = try XCTUnwrap(game.unitResults(.defense, at: rival, seasons: [season], people: people, film: &film))
        // Personnel is the snap-weighted staff read by the reviewing club, never the players' true grades.
        var reads: [Int: Double] = [:]
        for team in game.clubs {
            let unit = team.players.filter { StaffRole.defense.unitPositions.contains($0.position) }
            reads[team.id] = Double(unit.map { game.staffGrade(of: $0, for: rival) }.reduce(0, +)) / Double(unit.count)
        }
        // Other clubs' players are read with scouting error, so the reads differ from true grades.
        XCTAssertTrue(game.clubs.flatMap(\.players).contains { game.staffGrade(of: $0, for: rival) != $0.grade })
        var cache: [Int: Int] = [:]
        let personnel = game.unitPersonnel(film[season] ?? [], observer: rival, reads: &cache)
        for team in game.clubs { XCTAssertEqual(personnel[team.id] ?? 0, reads[team.id] ?? -1, accuracy: 1e-9) }
        let expected = 1 - (Career.standing(of: rival, in: reads) ?? 0)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0], expected, accuracy: 1e-9)
    }

    func testAUnitBelowItsPersonnelForTwoSeasonsCostsItsCoordinatorTheJob() throws {
        var (game, club) = try spring()
        let rival = (club + 1) % 32
        let last = game.year
        var archive: [Int: [PlayerSeason]] = [:]
        for team in game.clubs {
            for player in team.players where StaffRole.defense.unitPositions.contains(player.position)
                || StaffRole.offense.unitPositions.contains(player.position) {
                var line = PlayerLine()
                line.snaps = 500
                archive[player.id] = [last - 1, last].map { PlayerSeason(year: $0, club: team.id, line: line, position: player.position) }
            }
        }
        game.playerHistory = archive
        game.teamStatistics = [:]
        var table = Standings.table(game.schedule)
        for i in table.indices {
            table[i].wins = 8; table[i].losses = 9
            table[i].pointsAgainst = table[i].id == rival ? 500 : 300 + table[i].id
            table[i].pointsFor = table[i].id == rival ? 100 : 300 + table[i].id
        }
        game.history = [SeasonFinish(year: last - 1, champion: 0, runnerUp: 1, standings: table),
                        SeasonFinish(year: last, champion: 0, runnerUp: 1, standings: table)]
        let sitting = try XCTUnwrap(game.staffMember(.defense, club: rival))
        let installed = game.clubs[rival].plan.defense
        var film: [Int: [(player: Athlete, club: Int, snaps: Double)]] = [:]
        let office = try XCTUnwrap(game.staffOffice)
        let record = game.unitRecord(sitting, at: rival, office: office, people: game.currentPersonnel(), film: &film)
        XCTAssertEqual(record.count, 2)
        // The worst defense in the league is below its personnel unless its own read is the league's worst too.
        let read = try XCTUnwrap(record.last)
        guard read < 0 else { return }
        XCTAssertTrue(CoordinatorReview.shopsTheJob(record))
        // A slightly weaker coach in the installed system still beats a coordinator charged for the shortfall.
        let close = setPool(&game, .defense, Array(repeating: (installed, max(46, sitting.adaptation - 2)), count: 8))[0]
        var front = try XCTUnwrap(game.staffOffice)
        front.staffs[rival][front.staffs[rival].firstIndex { $0.role == .defense }!].teaching = close.teaching
        game.staffOffice = front
        let incumbent = try XCTUnwrap(front.staffs[rival].first { $0.role == .defense })
        let work = game.returningSystemWork(for: .defense, at: rival)
        XCTAssertLessThan(game.coordinatorValue(close, as: .defense, at: rival, office: front, systemWork: work),
                          game.coordinatorValue(incumbent, as: .defense, at: rival, office: front, systemWork: work) + 1e-9)
        // Every club with two seasons on film is reviewed; the GM's never is.
        // The rival's head calls the offense: its worst-in-league scoring is his, so the OC is not reviewed.
        let head = try XCTUnwrap(front.staffs[rival].firstIndex { $0.role == .head })
        front.staffs[rival][head].callsOffense = true
        let oc = try XCTUnwrap(front.staffs[rival].first { $0.role == .offense })
        game.staffOffice = front
        let changed = game.reviewCoordinators(&front, newHeads: [], year: last)
        XCTAssertEqual(front.staffs[rival].first { $0.role == .offense }?.id, oc.id)
        XCTAssertTrue(changed.contains(rival))
        XCTAssertFalse(changed.contains(club))
        // Clubs that finished lower choose first, so another may sign this coach; the rival still moves on.
        XCTAssertNotEqual(front.staffs[rival].first { $0.role == .defense }?.id, sitting.id)
        XCTAssertLessThanOrEqual(front.payroll(at: rival), front.budgets[rival])
        // Without the shortfall charge he keeps the job.
        XCTAssertNil(game.reviewReplacement(for: incumbent, at: rival, in: game.staffOffice!))
    }
}
