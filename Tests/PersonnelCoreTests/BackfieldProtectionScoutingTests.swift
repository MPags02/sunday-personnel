import XCTest
@testable import PersonnelCore

final class BackfieldProtectionScoutingTests: XCTestCase {
    func testFiledBackfieldRoleUsesOnlyProfessionalPickupWork() throws {
        let game = Career(seed: 98_437)
        var prospect = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .rb })
        prospect.boardRole = PlayerRole.backfieldProtection.name
        var line = PlayerLine()
        line.snaps = 8
        line.specialSnaps = 8
        XCTAssertEqual(prospect.professionalRoleSample(in: line), "Backfield protection · No offensive snaps")
        line.specialSnaps = nil
        line.rushes = 6
        XCTAssertEqual(prospect.professionalRoleSample(in: line), "Backfield protection · No pass-protection pickups recorded")
        var duties = ProAssignments()
        var work = PickupWork()
        work.sets = 15
        work.contacts = 12
        work.releases = 1
        duties.pickups = work
        var film = FilmCounts()
        film.assignments = duties
        line.film = film
        XCTAssertEqual(prospect.professionalRoleSample(in: line), "Backfield protection · Contact on 12/15 assigned pickups")
    }

    func testObservedRushContactsInformOnlyThisRoleAndDoNotSpendCareerRandomness() throws {
        var game = Career(seed: 98_409)
        let club = game.openings[0]
        try game.acceptJob(club)
        let role = PlayerRole.backfieldProtection
        let backs = try XCTUnwrap(game.draft).board.filter { $0.athlete.position == .rb && ($0.assignment(for: role)?.reps ?? 0) > 0 }
            .sorted { $0.assignment(for: role)!.reps < $1.assignment(for: role)!.reps }
        let sparse = try XCTUnwrap(backs.first), strongSample = try XCTUnwrap(backs.last)
        let rng = game.random
        for prospect in [sparse, strongSample] {
            let file = try XCTUnwrap(prospect.assignment(for: role))
            let tape = try XCTUnwrap(file.backfieldProtection)
            XCTAssertLessThanOrEqual(tape.contacts, tape.assignments)
            XCTAssertLessThanOrEqual(tape.assignments, tape.protectionSnaps)
            XCTAssertEqual(prospect.scoutingBrief(for: role, observer: club).takeaway, "No film study yet.")
            let grade = prospect.scoutingEstimate(observer: club, role: PlayerRole.options(at: .rb)[0])
            let offered = try XCTUnwrap(prospect.scoutingAssignments.first { $0.roleName == role.name })
            XCTAssertEqual(offered.coverage, ["Chart which assigned rushers he gets in front of."])
            try game.scout(prospect.id, method: .film, roleName: role.name)
            let studied = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
            XCTAssertEqual(studied.visits.last?.finding, tape.finding)
            XCTAssertNil(studied.visits.last?.runTiming)
            XCTAssertTrue(studied.individualRatings(observer: club).allSatisfy { $0.low == nil })
            XCTAssertEqual(grade, studied.scoutingEstimate(observer: club, role: PlayerRole.options(at: .rb)[0]))
            XCTAssertTrue(studied.scoutingBrief(for: role, observer: club).source.contains(tape.finding))
            if tape.assignments < 10 { XCTAssertEqual(tape.assessment, .sparse) }
        }
        XCTAssertEqual(game.random, rng)
        let thin = try XCTUnwrap(sparse.assignment(for: role)?.backfieldProtection)
        let large = try XCTUnwrap(strongSample.assignment(for: role)?.backfieldProtection)
        XCTAssertGreaterThan(thin.reading.variance, large.reading.variance)
    }

    func testSameOpportunitiesUseTheProPickupSkillAndKeepMissingOldTapeUnknown() throws {
        var game = Career(seed: 98_437)
        let club = game.openings[0]
        try game.acceptJob(club)
        let role = PlayerRole.backfieldProtection
        let i = try XCTUnwrap(game.draft?.board.firstIndex { $0.athlete.position == .rb })
        var player = try XCTUnwrap(game.draft?.board[i].athlete)
        let school = try XCTUnwrap(CollegeProgram.all.first { $0.offense == .protected })
        player.skills.power = 50
        player.skills.awareness = 40
        player.skills.technique = 45
        let low = BackfieldProtectionTape.chart(player, school: school, passingSnaps: 900)
        player.style.patience = 1 - player.style.patience
        player.skills.hands = 99
        XCTAssertEqual(BackfieldProtectionTape.chart(player, school: school, passingSnaps: 900), low)
        player.skills.power = 92
        player.skills.awareness = 96
        player.skills.technique = 90
        let high = BackfieldProtectionTape.chart(player, school: school, passingSnaps: 900)
        XCTAssertEqual(high.reps, low.reps)
        XCTAssertGreaterThan(high.wins, low.wins)
        XCTAssertGreaterThan(try XCTUnwrap(high.backfieldProtection).reading.center,
                             try XCTUnwrap(low.backfieldProtection).reading.center)
        game.draft?.board[i].collegeAssignments?.removeAll { $0.roleName == role.name }
        let old = try XCTUnwrap(game.draft?.board[i])
        XCTAssertFalse(old.scoutingAssignments.contains { $0.roleName == role.name })
        XCTAssertEqual(old.scoutingBrief(for: role, observer: club).takeaway, "No college pickups to evaluate.")
        XCTAssertTrue(old.scoutingBrief(for: role, observer: club).source.contains("No college protection chart on file"))
        let remaining = game.draft?.remainingVisits
        XCTAssertThrowsError(try game.scout(old.id, method: .film, roleName: role.name))
        XCTAssertEqual(remaining, game.draft?.remainingVisits)
    }
}
