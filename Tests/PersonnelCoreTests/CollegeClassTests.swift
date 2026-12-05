import XCTest
@testable import PersonnelCore

final class CollegeClassTests: XCTestCase {
    func testRunTimingIsLearnedFromTheSameCollegeCarriesAndSurvivesTheSave() throws {
        var game = Career(seed: 31)
        let club = game.openings[0]
        try game.acceptJob(club)
        let index = try XCTUnwrap(game.draft?.board.firstIndex { $0.athlete.position == .rb })
        let prospect = try XCTUnwrap(game.draft?.board[index])
        let role = PlayerRole.options(at: .rb)[0]
        let assignment = try XCTUnwrap(prospect.assignment(for: role))
        var quick = prospect, patient = prospect
        quick.athlete.style.patience = 0
        patient.athlete.style.patience = 1
        XCTAssertEqual(quick.scoutingEstimate(observer: club, role: role), patient.scoutingEstimate(observer: club, role: role))
        func study(_ player: Prospect) throws -> Prospect {
            var copy = game
            copy.draft?.board[index] = player
            try copy.scout(player.id, method: .workout)
            XCTAssertNil(copy.draft?.board[index].visits.last?.runTiming)
            try copy.scout(player.id, method: .film, roleName: role.name)
            return try XCTUnwrap(copy.draft?.board[index])
        }
        let first = try study(quick), second = try study(patient)
        let a = try XCTUnwrap(first.visits.last?.runTiming), b = try XCTUnwrap(second.visits.last?.runTiming)
        XCTAssertEqual(a.developing.total + a.penetration.total + a.open.total, assignment.reps)
        XCTAssertEqual([a.developing.total, a.penetration.total, a.open.total], [b.developing.total, b.penetration.total, b.open.total])
        XCTAssertLessThan(a.developing.pressed + a.open.pressed + a.penetration.pressed, b.developing.pressed + b.open.pressed + b.penetration.pressed)
        XCTAssertEqual(try study(quick).visits.last?.runTiming, a)
        let restored = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(first))
        XCTAssertEqual(restored.originalScoutingNotes, first.originalScoutingNotes)
        XCTAssertTrue(restored.originalScoutingNotes.contains { $0.contains(a.lines[0]) })
    }

    func testAFullSeasonOfProtectionHelpDoesNotCountAsIsolatedFilm() throws {
        var career = Career(seed: 191)
        let club = career.openings[0]
        try career.acceptJob(club)
        let index = try XCTUnwrap(career.draft?.board.firstIndex { $0.athlete.position == .ot })
        let original = try XCTUnwrap(career.draft?.board[index])
        let role = PlayerRole.options(at: .ot)[0]
        let duty = try XCTUnwrap(original.assignment(for: role))
        func study(reps: Int) throws -> Prospect {
            var game = career
            game.draft!.board[index].collegeAssignments![0] = CollegeAssignment(roleName: role.name, unit: duty.unit, reps: reps,
                wins: reps * 3 / 4, primaryWins: reps * 3 / 4, supportingWins: reps / 2)
            let clock = game.random
            try game.scout(original.id, method: .film, roleName: role.name)
            try game.scout(original.id, method: .workout)
            try game.scout(original.id, method: .interview)
            XCTAssertEqual(game.random, clock)
            return game.draft!.board[index]
        }
        let thin = try study(reps: 4), thick = try study(reps: 200)
        XCTAssertEqual(thin.collegeSnaps, thick.collegeSnaps)
        XCTAssertEqual(thin.visits[0].finding, "Unassisted pass sets · 3/4 wins\nSmall film sample")
        XCTAssertTrue(thick.visits[0].finding.contains("Hand technique · 150/200"))
        let legacy = ScoutVisit(method: .film, year: 2026, week: 1, source: "Scout",
                                finding: "4 unassisted pass sets, 3 graded as wins. Too few examples.")
        XCTAssertEqual(legacy.displayFinding, "4 unassisted pass sets, 3 graded as wins.\nToo few examples.")
        XCTAssertLessThan(thick.scoutingEstimate(observer: club, role: role).uncertainty,
                          thin.scoutingEstimate(observer: club, role: role).uncertainty)
        let hand = try XCTUnwrap(thin.individualRatings(observer: club).first { $0.label == "Hand technique" })
        let documented = try XCTUnwrap(thick.individualRatings(observer: club).first { $0.label == hand.label })
        XCTAssertLessThan(try XCTUnwrap(documented.high) - XCTUnwrap(documented.low), try XCTUnwrap(hand.high) - XCTUnwrap(hand.low))
        let other = PlayerRole.options(at: .ot)[1]
        XCTAssertEqual(thin.scoutingEstimate(observer: club, role: other), thick.scoutingEstimate(observer: club, role: other))
        let restored = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(thin))
        XCTAssertEqual(restored, thin)
        XCTAssertEqual(restored.originalScoutingNotes, thin.originalScoutingNotes)
        XCTAssertEqual(restored.individualRatings(observer: (club + 1) % 32).map(\.low), thin.individualRatings(observer: club).map(\.low))
    }

    func testMissingTapeCostsNoVisitAndPhysicalTestingOnlyChangesRelevantRoles() throws {
        var game = Career(seed: 102)
        let club = game.openings[0]
        try game.acceptJob(club)
        let index = try XCTUnwrap(game.draft?.board.firstIndex { $0.athlete.position == .cb })
        let p = game.draft!.board[index], roles = PlayerRole.options(at: .cb)
        let man = roles[0], zone = roles[1]
        game.draft!.board[index].collegeAssignments![0] = CollegeAssignment(roleName: man.name, unit: "charted man snaps",
            reps: 0, wins: 0, primaryWins: 0, supportingWins: 0)
        let before = game
        XCTAssertThrowsError(try game.scout(p.id, method: .film, roleName: man.name)) { XCTAssertEqual($0 as? DraftError, .noFilm) }
        XCTAssertEqual(before, game)
        try game.scout(p.id, method: .workout)
        let tested = game.draft!.board[index]
        XCTAssertEqual(p.scoutingEstimate(observer: club, role: zone), tested.scoutingEstimate(observer: club, role: zone))
        XCTAssertLessThan(tested.scoutingEstimate(observer: club, role: man).uncertainty, p.scoutingEstimate(observer: club, role: man).uncertainty)
        XCTAssertNotNil(tested.individualRatings(observer: club).first { $0.label == "Closing speed" }?.low)
        XCTAssertNil(tested.individualRatings(observer: club).first { $0.label == "Coverage technique" }?.low)
    }

    func testVisitCoverageUsesAvailableTapeAndMatchesTheRatingsActuallyFiled() throws {
        var game = Career(seed: 191)
        let club = game.openings[0]
        try game.acceptJob(club)
        let board = try XCTUnwrap(game.draft).board
        for position in Position.allCases {
            let p = try XCTUnwrap(board.first { $0.athlete.position == position })
            for option in p.scoutingAssignments {
                var copy = game
                try copy.scout(p.id, method: option.method, roleName: option.roleName)
                let filed = try XCTUnwrap(copy.draft?.board.first { $0.id == p.id })
                let ratings = filed.individualRatings(observer: club).filter { $0.low != nil }
                XCTAssertEqual(Set(ratings.map(\.label)), Set(option.firstLook))
                XCTAssertTrue(option.crossCheck.isEmpty)
                XCTAssertFalse(filed.scoutingAssignments.contains { $0.id == option.id })
                for next in filed.scoutingAssignments {
                    let known = Set(ratings.map(\.label))
                    XCTAssertTrue(known.isDisjoint(with: next.firstLook))
                    XCTAssertTrue(Set(next.crossCheck).isSubset(of: known))
                }
            }
        }
        var tackle = try XCTUnwrap(board.first { $0.athlete.position == .ot })
        let role = PlayerRole.options(at: .ot)[0]
        let i = try XCTUnwrap(tackle.collegeAssignments?.firstIndex { $0.roleName == role.name })
        let tape = tackle.collegeAssignments![i]
        tackle.collegeAssignments![i] = CollegeAssignment(roleName: role.name, unit: tape.unit, reps: 0,
                                                          wins: 0, primaryWins: 0, supportingWins: 0)
        XCTAssertFalse(tackle.scoutingAssignments.contains { $0.roleName == role.name })
        XCTAssertEqual(tackle.individualRatings(observer: club).first { $0.label == "Hand technique" }?.evidence,
                       "No college tape for this skill")
        tackle.collegeAssignments = nil
        XCTAssertTrue(tackle.scoutingAssignments.contains { $0.roleName == role.name })
        XCTAssertEqual(tackle.individualRatings(observer: club).first { $0.label == "Hand technique" }?.evidence,
                       "Study pass protector film")
        tackle.teamID = club
        XCTAssertTrue(tackle.scoutingAssignments.isEmpty)
    }

    func testEveryClubReadsTheSameCollegeShowingRatherThanTheTruth() throws {
        var rng = RandomSource(seed: 4_417)
        let office = DraftOffice(year: 2029, random: &rng)
        // The gap is shared, so the league's average read follows what the prospect showed in college (#343).
        let misread = office.board.filter { p in
            guard let shown = p.collegeShowing else { return false }
            return abs(shown.grade(at: p.athlete.position) - Double(p.athlete.grade)) >= 6
        }
        XCTAssertGreaterThan(misread.count, office.board.count / 10)
        for p in misread {
            let average = Double((0..<32).map { p.scoutingEstimate(observer: $0).midpoint }.reduce(0, +)) / 32
            let shown = p.scoutedAthlete.skills.grade(at: p.athlete.position)
            XCTAssertLessThan(abs(average - shown), abs(average - Double(p.athlete.grade)), "prospect \(p.id)")
        }
    }

    func testProDayProspectsDeepenTheClassWithoutAddingTopTalent() throws {
        var core: [Int] = [], proDay: [Int] = [], topProDay = 0, top = 0
        for year in 2030..<2042 {
            var random = RandomSource(seed: UInt64(year) * 7_919)
            let prospects = CollegeClass.generate(year: year, random: &random)
            XCTAssertEqual(prospects.count, CollegeClass.trackedProspects)
            for (i, p) in prospects.enumerated() { (i < CollegeClass.coreProspects ? { core.append(p.athlete.grade) } : { proDay.append(p.athlete.grade) })() }
            // The 32 best players in the class are a first round's worth of talent.
            let best = prospects.indices.sorted { prospects[$0].athlete.grade > prospects[$1].athlete.grade }.prefix(32)
            top += best.count
            topProDay += best.filter { $0 >= CollegeClass.coreProspects }.count
        }
        let mean = { (grades: [Int]) in Double(grades.reduce(0, +)) / Double(grades.count) }
        // The combine passed them over (#343): they come from the lower half of the class.
        XCTAssertLessThan(mean(proDay), mean(core) - 3)
        XCTAssertLessThan(Double(topProDay) / Double(top), 0.05)
    }

    func testClassesVaryInSupplyAndSchoolContextAndReproduceFromSeed() throws {
        var counts = Set<Int>(), early = Set<Int>()
        for seed: UInt64 in [31, 418, 731, 901, 1157] {
            var rng = RandomSource(seed: seed), copy = rng
            let office = DraftOffice(year: 2029, random: &rng)
            XCTAssertEqual(office, DraftOffice(year: 2029, random: &copy))
            XCTAssertEqual(office.board.count, CollegeClass.trackedProspects)
            XCTAssertEqual(Set(office.board.map(\.id)).count, CollegeClass.trackedProspects)
            XCTAssertEqual(office.remainingSupply.values.reduce(0) { $0 + $1.early }, 96)
            let tackles = try XCTUnwrap(office.remainingSupply[.ot])
            counts.insert(tackles.total)
            early.insert(tackles.early)
            let schools = Dictionary(grouping: office.board, by: \.school)
            for prospect in office.board {
                let jobs = try XCTUnwrap(prospect.collegeAssignments)
                XCTAssertEqual(jobs.map(\.roleName), PlayerRole.options(at: prospect.athlete.position).map(\.name))
                XCTAssertLessThanOrEqual(jobs.reduce(0) { $0 + $1.reps }, prospect.collegeSnaps)
                for job in jobs {
                    XCTAssertTrue([job.wins, job.primaryWins, job.supportingWins].allSatisfy { (0...job.reps).contains($0) })
                }
                if prospect.athlete.position == .k {
                    XCTAssertEqual(prospect.collegeProduction, "\(jobs[0].wins + jobs[1].wins)/\(jobs[0].reps + jobs[1].reps) field goals")
                }
            }
            XCTAssertGreaterThan(schools.count, 38)
            for prospects in schools.values {
                XCTAssertLessThanOrEqual(prospects.count, 10)
                XCTAssertLessThanOrEqual(prospects.filter { $0.athlete.position == .qb }.count, 1)
            }
            for qb in office.board where qb.athlete.position == .qb {
                let school = try XCTUnwrap(CollegeProgram.all.first { $0.name == qb.school })
                XCTAssertTrue(qb.collegeNote.contains(school.offense.rawValue.lowercased()))
                XCTAssertEqual(qb.region, school.region)
            }
            XCTAssertGreaterThan(Set(office.board.map(\.collegeNote)).count, 170)
        }
        XCTAssertGreaterThan(counts.count, 2)
        XCTAssertGreaterThan(early.count, 2)
    }

    func testBoardDepletionAndDraftCapitalChangeAlternatives() throws {
        var random = RandomSource(seed: 111), draft = DraftOffice(year: 2027, random: &random)
        let index = try XCTUnwrap(draft.board.firstIndex { ($0.publicRank ?? 999) <= 96 && $0.athlete.position == .ot })
        let before = try XCTUnwrap(draft.remainingSupply[.ot])
        draft.board[index].teamID = 0
        let after = try XCTUnwrap(draft.remainingSupply[.ot])
        XCTAssertEqual(after.early, before.early - 1)
        XCTAssertEqual(after.total, before.total - 1)
        let thin = DraftSupply(total: 7, early: 1, middle: 2)
        let deep = DraftSupply(total: 28, early: 13, middle: 8)
        XCTAssertGreaterThan(thin.veteranBidFactor(at: .ot, earlyPicks: 2), deep.veteranBidFactor(at: .ot, earlyPicks: 2))
        XCTAssertEqual(thin.veteranBidFactor(at: .ot, earlyPicks: 0), deep.veteranBidFactor(at: .ot, earlyPicks: 0))
    }
}
