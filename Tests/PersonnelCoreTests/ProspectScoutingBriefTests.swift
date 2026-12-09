import XCTest
@testable import PersonnelCore

final class ProspectScoutingBriefTests: XCTestCase {
    /// The first prospect on the board, across a few leagues, whose scouting files show the property under test.
    private func firstProspect(seeds: [UInt64], where matches: (Career, Int, Prospect) throws -> Bool) throws -> (Career, Int, Prospect)? {
        for seed in seeds {
            var career = Career(seed: seed)
            let club = try XCTUnwrap(career.openings.first)
            try career.acceptJob(club)
            for prospect in career.draft?.board ?? [] where try matches(career, club, prospect) {
                return (career, club, prospect)
            }
        }
        return nil
    }

    func testACrossCheckCanTipAProjectionWithoutBecomingAnObservedCollegeWin() throws {
        let seeds: [UInt64] = Array(85391...85400)
        for (roleName, method) in [("Field stretcher", ScoutMethod.workout), ("Zone coverage", .interview)] {
            let source = method == .workout ? "workout" : "interview"
            func files(_ base: Career, _ club: Int, _ prospect: Prospect) throws -> (film: ProspectScoutingBrief, mixed: ProspectScoutingBrief, career: Career)? {
                guard let role = PlayerRole.options(at: prospect.athlete.position).first(where: { $0.name == roleName }),
                      prospect.collegeAssignments?.contains(where: { $0.roleName == roleName }) == true else { return nil }
                var career = base
                try career.scout(prospect.id, method: .film, roleName: roleName)
                let film = try XCTUnwrap(career.draft?.board.first { $0.id == prospect.id }).scoutingBrief(for: role, observer: club)
                try career.scout(prospect.id, method: method)
                let mixed = try XCTUnwrap(career.draft?.board.first { $0.id == prospect.id }).scoutingBrief(for: role, observer: club)
                return (film, mixed, career)
            }
            let found = try firstProspect(seeds: seeds) { career, club, prospect in
                guard let read = try files(career, club, prospect) else { return false }
                return read.mixed.takeaway.contains("suggests") && read.mixed.strength?.contains(source) == true
            }
            let (base, club, prospect) = try XCTUnwrap(found, roleName)
            let read = try XCTUnwrap(try files(base, club, prospect))
            XCTAssertTrue(read.film.takeaway.hasSuffix("?"))
            XCTAssertTrue(read.mixed.takeaway.contains(source), read.mixed.takeaway)
            XCTAssertFalse(read.mixed.takeaway.contains(where: { $0.isNumber }))
            let detail = try XCTUnwrap(read.mixed.strength)
            XCTAssertNotNil(detail.range(of: #"\d+/\d+"#, options: .regularExpression), detail)
            let mixed = try XCTUnwrap(read.career.draft?.board.first { $0.id == prospect.id })
            XCTAssertEqual(mixed.collegeAssignments, prospect.collegeAssignments)
            let role = try XCTUnwrap(PlayerRole.options(at: prospect.athlete.position).first { $0.name == roleName })
            let saved = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(mixed))
            XCTAssertEqual(saved.scoutingBrief(for: role, observer: club), read.mixed)
        }

        let guardFound = try firstProspect(seeds: seeds) { base, club, prospect in
            guard prospect.athlete.position == .og else { return false }
            var mixed = base
            let movement = PlayerRole.options(at: .og)[1]
            try mixed.scout(prospect.id, method: .film, roleName: movement.name)
            try mixed.scout(prospect.id, method: .workout)
            let brief = try XCTUnwrap(mixed.draft?.board.first { $0.id == prospect.id }).scoutingBrief(for: movement, observer: club)
            return brief.strength != nil && brief.concern != nil && brief.takeaway.contains("Workout")
        }
        let (guardBase, guardClub, guardFile) = try XCTUnwrap(guardFound)
        var mixed = guardBase
        let movement = PlayerRole.options(at: guardFile.athlete.position)[1]
        try mixed.scout(guardFile.id, method: .film, roleName: movement.name)
        try mixed.scout(guardFile.id, method: .workout)
        let mixedBrief = try XCTUnwrap(mixed.draft?.board.first { $0.id == guardFile.id }).scoutingBrief(for: movement, observer: guardClub)
        XCTAssertTrue(mixedBrief.takeaway.contains("Workout"), mixedBrief.takeaway)
        XCTAssertLessThanOrEqual(mixedBrief.takeaway.count, 85)

        let role = PlayerRole.options(at: .ot)[0]
        let blockerFound = try firstProspect(seeds: seeds) { base, club, prospect in
            guard prospect.athlete.position == .ot else { return false }
            // A supported film read that an interview leaves standing.
            var career = base
            try career.scout(prospect.id, method: .film, roleName: role.name)
            let film = try XCTUnwrap(career.draft?.board.first { $0.id == prospect.id }).scoutingBrief(for: role, observer: club).takeaway
            try career.scout(prospect.id, method: .interview)
            let after = try XCTUnwrap(career.draft?.board.first { $0.id == prospect.id }).scoutingBrief(for: role, observer: club).takeaway
            return film == "Holds up alone as a pass blocker." && after == film
        }
        var (base, club, blocker) = try XCTUnwrap(blockerFound)
        try base.scout(blocker.id, method: .film, roleName: role.name)
        let supported = try XCTUnwrap(base.draft?.board.first { $0.id == blocker.id }).scoutingBrief(for: role, observer: club).takeaway
        try base.scout(blocker.id, method: .interview)
        blocker = try XCTUnwrap(base.draft?.board.first { $0.id == blocker.id })
        XCTAssertEqual(blocker.scoutingBrief(for: role, observer: club).takeaway, supported)
    }

    func testAConflictingWorkoutAndFilmReadingKeepTheirOwnEvidence() throws {
        let role = PlayerRole.options(at: .c)[1]
        let expected = "Check his movement speed."
        func filed(_ base: Career, _ club: Int, _ id: Int) throws -> ProspectScoutingBrief {
            var game = base
            try game.scout(id, method: .film, roleName: role.name)
            try game.scout(id, method: .workout)
            return try XCTUnwrap(game.draft?.board.first { $0.id == id }).scoutingBrief(for: role, observer: club)
        }
        let found = try firstProspect(seeds: Array(87037...87336)) { base, club, prospect in
            // Guards and centers share this job and its reach block chart.
            guard [.c, .og].contains(prospect.athlete.position) else { return false }
            let read = try filed(base, club, prospect.id)
            guard read.takeaway.hasSuffix(expected), read.concern?.contains("reach blocks") == true,
                  let chart = prospect.collegeAssignments?.firstIndex(where: { $0.roleName == role.name }),
                  let index = base.draft?.board.firstIndex(where: { $0.id == prospect.id }) else { return false }
            // A slow enough workout that a strong contrary chart puts the scouts at odds.
            var contrary = base
            contrary.draft?.board[index].collegeAssignments?[chart] = CollegeAssignment(
                roleName: role.name, unit: "reach blocks", reps: 13, wins: 12, primaryWins: 12, supportingWins: 13)
            return try filed(contrary, club, prospect.id).takeaway.contains("Scouts disagree")
        }
        var (game, club, player) = try XCTUnwrap(found)
        let index = try XCTUnwrap(game.draft?.board.firstIndex { $0.id == player.id })
        let read = try filed(game, club, player.id)
        let mixed = try XCTUnwrap(read.concern)
        XCTAssertNotNil(mixed.range(of: #"workout movement speed \d+–\d+"#, options: .regularExpression), mixed)
        XCTAssertTrue(mixed.contains("reach blocks"), mixed)
        XCTAssertTrue(read.source.contains("Game film") && read.source.contains("Position workout"))

        // Give a second scout a genuinely contrary chart; retain the same player and test.
        let chart = try XCTUnwrap(player.collegeAssignments?.firstIndex { $0.roleName == role.name })
        game.draft?.board[index].collegeAssignments?[chart] = CollegeAssignment(
            roleName: role.name, unit: "reach blocks", reps: 13, wins: 12, primaryWins: 12, supportingWins: 13)
        player = try XCTUnwrap(game.draft?.board[index])
        let counter = try filed(game, club, player.id)
        XCTAssertTrue(counter.takeaway.contains("Scouts disagree on his movement speed."), counter.takeaway)
        XCTAssertTrue(counter.concern?.contains("12/13 reach blocks") == true)
        XCTAssertTrue(counter.concern?.contains("workout movement speed") == true)
    }

    func testSoloPassReportUsesOnlyAFiledWorkoutForWideSpeedOrAFirmAnchor() throws {
        for wins in [0, 360] {
            let full = CollegeAssignment(roleName: "Pass protector", unit: "unassisted pass sets", reps: 360,
                                         wins: wins, primaryWins: wins, supportingWins: wins)
            XCTAssertFalse(full.limitedSoloSets)
        }
        var jobs = Set<String>()
        // Each kind of finding appears within a few draft classes.
        for seed: UInt64 in 94827...94846 where jobs.count < 4 {
        var base = Career(seed: seed)
        let club = try XCTUnwrap(base.openings.first)
        try base.acceptJob(club)
        for prospect in try XCTUnwrap(base.draft).board where [.ot, .og, .c].contains(prospect.athlete.position) {
            let edge = prospect.athlete.position == .ot
            let role = PlayerRole.options(at: prospect.athlete.position)[0]
            let skill: PersonnelSkill = edge ? .speed : .power
            let benchmark = edge ? 51 : 66
            var game = base
            try game.scout(prospect.id, method: .film, roleName: role.name)
            let before = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
            XCTAssertFalse(before.scoutingBrief(for: role, observer: club).source.contains("Position workout"))
            if before.assignment(for: role)?.limitedSoloSets == true {
                XCTAssertEqual(before.scoutingBrief(for: role, observer: club).takeaway, "Few solo pass sets on film.")
            }
            try game.scout(prospect.id, method: .workout)
            let filed = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
            let rating = try XCTUnwrap(filed.individualRatings(observer: club).first { $0.id == skill.rawValue })
            let low = try XCTUnwrap(rating.low), high = try XCTUnwrap(rating.high)
            let brief = filed.scoutingBrief(for: role, observer: club)
            guard low > benchmark || high < benchmark else {
                let power = try XCTUnwrap(filed.individualRatings(observer: club).first { $0.id == PersonnelSkill.power.rawValue })
                let anchorLow = try XCTUnwrap(power.low), anchorHigh = try XCTUnwrap(power.high)
                let showsTackleAnchor = edge && (anchorLow > 66 || anchorHigh < 66)
                XCTAssertEqual(brief.source.contains("Position workout"), showsTackleAnchor)
                continue
            }
            let strong = low > benchmark
            let ratingLabel = rating.label
            let weak = ScoutedRating(id: skill.rawValue, label: ratingLabel, low: 30, high: 50, evidence: "Position workout")
            let good = ScoutedRating(id: skill.rawValue, label: ratingLabel, low: 70, high: 90, evidence: "Position workout")
            let weakPrior = filed.initialRoleReading(role, observer: club, measurements: [weak])
            let goodPrior = filed.initialRoleReading(role, observer: club, measurements: [good])
            XCTAssertGreaterThan(goodPrior.center, weakPrior.center)
            XCTAssertEqual(goodPrior.variance, weakPrior.variance)
            let detail = try XCTUnwrap(strong ? brief.strength : brief.concern)
            XCTAssertTrue(brief.source.contains("Position workout"))
            XCTAssertTrue(detail.hasSuffix("\(rating.label.lowercased()) \(low)–\(high)"))
            if filed.assignment(for: role)?.limitedSoloSets == true {
                XCTAssertTrue(brief.takeaway.contains("Few solo pass sets on film."))
                XCTAssertEqual(brief.question, "How does he hold up on more solo sets?")
            } else {
                XCTAssertTrue(edge ? brief.takeaway.contains(strong ? "mirror" : "Speed off the edge") :
                                     brief.takeaway.contains("inside"))
            }
            XCTAssertLessThanOrEqual(brief.takeaway.count, 85)
            jobs.insert("\(edge ? "edge" : "inside")-\(strong ? "strong" : "weak")")
            let restored = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(filed))
            XCTAssertEqual(restored.scoutingBrief(for: role, observer: club), brief)
        }
        }
        XCTAssertEqual(jobs, ["edge-strong", "edge-weak", "inside-strong", "inside-weak"])
    }

    func testAnOutsideSetUsesTheFiledAnchorWhenTheTacklesFeetAreStillUncertain() throws {
        let role = PlayerRole.options(at: .ot)[0]
        // A tackle whose workout leaves his feet uncertain but his anchor clear, found by that property.
        var found: (Career, Int, Prospect, Prospect)?
        search: for seed: UInt64 in 106724...106783 {
            var base = Career(seed: seed)
            let club = try XCTUnwrap(base.openings.first)
            try base.acceptJob(club)
            for prospect in try XCTUnwrap(base.draft).board where prospect.athlete.position == .ot {
                var game = base
                try game.scout(prospect.id, method: .film, roleName: role.name)
                let untested = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
                try game.scout(prospect.id, method: .workout)
                let filed = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
                if filed.scoutingBrief(for: role, observer: club).takeaway.contains("hold his ground against a tight rush") {
                    found = (game, club, untested, filed)
                    break search
                }
            }
        }
        let (_, club, untested, filed) = try XCTUnwrap(found)
        XCTAssertFalse(untested.scoutingBrief(for: role, observer: club).source.contains("Position workout"))
        let brief = filed.scoutingBrief(for: role, observer: club)
        XCTAssertTrue(brief.takeaway.contains("hold his ground against a tight rush"), brief.takeaway)
        XCTAssertFalse(brief.takeaway.contains("wide rusher"))
        XCTAssertTrue(brief.strength?.contains("Workout · anchor strength") == true)
        XCTAssertTrue(brief.source.contains("Position workout"))
        let weak = ScoutedRating(id: PersonnelSkill.power.rawValue, label: "Anchor strength", low: 40, high: 54, evidence: "Workout")
        let strong = ScoutedRating(id: PersonnelSkill.power.rawValue, label: "Anchor strength", low: 76, high: 90, evidence: "Workout")
        let weakRead = filed.initialRoleReading(role, observer: club, measurements: [weak])
        let strongRead = filed.initialRoleReading(role, observer: club, measurements: [strong])
        XCTAssertGreaterThan(strongRead.center, weakRead.center)
        XCTAssertEqual(strongRead.variance, weakRead.variance)
        XCTAssertEqual(filed.collegeAssignments, untested.collegeAssignments)
        let saved = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(filed))
        XCTAssertEqual(saved.scoutingBrief(for: role, observer: club), brief)
    }

    func testCatchingUsesDeliveredTargetsWhileOffBallSkillsUseTheRoutes() throws {
        var game = Career(seed: 6026)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let prospects = try XCTUnwrap(game.draft).board
        for position: Position in [.wr, .te] {
            let role = PlayerRole.options(at: position)[1]
            let p = try XCTUnwrap(prospects.first { prospect in
                prospect.athlete.position == position && (prospect.assignment(for: role)?.receiving?.catchable ?? 0) > 0
            })
            let file = try XCTUnwrap(p.assignment(for: role))
            let receiving = try XCTUnwrap(file.receiving)
            XCTAssertLessThanOrEqual(receiving.catches, receiving.catchable)
            XCTAssertLessThanOrEqual(receiving.catchable, receiving.targets)
            XCTAssertLessThan(receiving.targets, file.reps)
            var trial = game
            try trial.scout(p.id, method: .film, roleName: role.name)
            let saved = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(
                try XCTUnwrap(trial.draft?.board.first { $0.id == p.id })))
            let ratings = saved.individualRatings(observer: club)
            XCTAssertTrue(try XCTUnwrap(ratings.first { $0.id == PersonnelSkill.hands.rawValue }).evidence.contains("\(receiving.catchable) catchable throws"))
            let other = try XCTUnwrap(ratings.first { $0.id != PersonnelSkill.hands.rawValue && $0.low != nil })
            XCTAssertTrue(other.evidence.contains("\(file.reps) reps"))
            XCTAssertTrue(try XCTUnwrap(saved.visits.first).report.contains(receiving.finding))
            if position == .te { XCTAssertTrue(try XCTUnwrap(p.collegeProduction).hasPrefix("\(receiving.catches) catches")) }
        }
    }

    func testUnchartedAndEmptyHandsFilmPreserveOnlyEarnedWorkoutEvidence() throws {
        var base = Career(seed: 6026)
        let club = try XCTUnwrap(base.openings.first)
        try base.acceptJob(club)
        let role = PlayerRole.options(at: .te)[1]
        let index = try XCTUnwrap(base.draft?.board.firstIndex { $0.athlete.position == .te })
        let id = try XCTUnwrap(base.draft?.board[index].id)
        let job = try XCTUnwrap(base.draft?.board[index].collegeAssignments?.firstIndex { $0.roleName == role.name })
        for tape: CollegeReceivingTape? in [nil, .init(targets: 4, catchable: 0, catches: 0)] {
            var game = base
            game.draft?.board[index].collegeAssignments?[job].receiving = tape
            let p = try XCTUnwrap(game.draft?.board[index])
            let file = try XCTUnwrap(p.assignment(for: role))
            let read = file.reading(role: role, skill: .hands, staff: 150, observer: club, playerID: id)
            XCTAssertGreaterThan(read.variance, 100_000)
            let plan = try XCTUnwrap(p.scoutingAssignments.first { $0.roleName == role.name })
            XCTAssertFalse(plan.firstLook.contains("Catching"))
            try game.scout(id, method: .workout)
            let trained = try XCTUnwrap(game.draft?.board[index].individualRatings(observer: club).first { $0.label == "Catching" })
            try game.scout(id, method: .film, roleName: role.name)
            let filed = try XCTUnwrap(game.draft?.board[index])
            let current = try XCTUnwrap(filed.individualRatings(observer: club).first { $0.label == "Catching" })
            XCTAssertEqual(trained.low, current.low)
            XCTAssertEqual(trained.high, current.high)
            XCTAssertEqual(current.evidence, "Position workout")
            XCTAssertTrue(try XCTUnwrap(filed.visits.last).report.lowercased().contains("catchable"))
            XCTAssertFalse(filed.scoutingBrief(for: role, observer: club).strength?.contains("safe hands") ?? false)
        }
        var visit = ScoutVisit(method: .film, year: 2026, week: 1, source: "Original scout",
                               finding: "Pass routes · 78/147 wins\nCatching · 88/147\nSpeed · 102/147", roleName: role.name)
        XCTAssertEqual(visit.displayFinding, "Pass routes · 78/147 wins\nCatching · Catchable throws uncharted\nSpeed · 102/147")
        visit.roleName = "Pass protector"
        XCTAssertEqual(visit.displayFinding, visit.finding)
    }

    func testWorkoutTakeawaysShowTheFiledDrillRegardlessOfBoardRole() throws {
        var career = Career(seed: 76314)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        for position: Position in [.qb, .og, .k, .p] {
            let prospect = try XCTUnwrap(career.draft?.board.first { $0.athlete.position == position })
            var trial = career
            try trial.scout(prospect.id, method: .workout)
            let workedOut = try XCTUnwrap(trial.draft?.board.first { $0.id == prospect.id })
            let visit = try XCTUnwrap(workedOut.visits.last)
            let ratings = workedOut.individualRatings(observer: club)
            if position == .k { XCTAssertTrue(visit.finding.contains("field goals")) }
            if position == .p { XCTAssertTrue(visit.finding.contains("punts")) }
            for role in PlayerRole.options(at: position) {
                let brief = workedOut.scoutingBrief(for: role, observer: club)
                XCTAssertEqual(brief.takeaway, "Workout · " + visit.finding)
                XCTAssertTrue(brief.source.contains(visit.source))
                let measuredRanges = ratings.compactMap { rating -> String? in
                    guard let skill = PersonnelSkill(rawValue: rating.id), skill.workoutWeight > 0, role.contribution(of: skill) > 0,
                          let low = rating.low, let high = rating.high else { return nil }
                    return "\(rating.label.lowercased()) \(low)–\(high)"
                }
                for projection in [brief.strength, brief.concern].compactMap({ $0 }) {
                    XCTAssertTrue(measuredRanges.contains(where: { projection.hasSuffix($0) }), projection)
                }
            }
        }
    }

    func testInterviewTakeawaySurvivesRoleChangesUntilRoleFilmIsStudied() throws {
        var game = Career(seed: 41936)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        var seen = Set<String>()
        for prospect in try XCTUnwrap(game.draft).board {
            guard [.ot, .wr, .lb].contains(prospect.athlete.position) else { continue }
            var visitGame = game
            try visitGame.scout(prospect.id, method: .interview)
            let interviewed = try XCTUnwrap(visitGame.draft?.board.first { $0.id == prospect.id })
            let meeting = try XCTUnwrap(interviewed.visits.first)
            let finding = try XCTUnwrap(ScoutInterviewResponse(rawValue: meeting.finding))
            for role in PlayerRole.options(at: prospect.athlete.position) {
                let brief = interviewed.scoutingBrief(for: role, observer: club)
                XCTAssertEqual(brief.takeaway, finding.takeaway)
                XCTAssertTrue(brief.source.contains(meeting.source))
                XCTAssertTrue(brief.source.contains(meeting.dateLabel))
            }
            seen.insert(finding.takeaway)
            if seen.count == 2 { break }
        }
        XCTAssertEqual(seen.count, 2)
    }

    func testFilmOfAnotherRoleNamesTheRoleStillToStudy() throws {
        var career = Career(seed: 31)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let protection = PlayerRole.backfieldProtection
        let running = PlayerRole.options(at: .rb).filter { !$0.chartsBackfieldProtection }
        let back = try XCTUnwrap(try XCTUnwrap(career.draft).board.first { prospect in
            prospect.athlete.position == .rb && prospect.assignment(for: protection)?.backfieldProtection.map { $0.assignments > 0 } == true
                && running.filter { (prospect.assignment(for: $0)?.reps ?? 0) > 0 }.count >= 2
        })
        let roles = running.filter { (back.assignment(for: $0)?.reps ?? 0) > 0 }
        for role in [roles[0], roles[1], protection] {
            XCTAssertEqual(back.scoutingBrief(for: role, observer: club).takeaway, "No film study yet.")
        }
        let confidence = back.scoutingEstimate(observer: club, role: roles[1]).confidence
        for (studied, missing) in [(roles[0], [roles[1], protection]), (protection, roles)] {
            var game = career
            try game.scout(back.id, method: .film, roleName: studied.name)
            let filed = try XCTUnwrap(game.draft?.board.first { $0.id == back.id })
            XCTAssertFalse(filed.scoutingBrief(for: studied, observer: club).takeaway.hasSuffix("film study yet."))
            for role in missing {
                XCTAssertEqual(filed.scoutingBrief(for: role, observer: club).takeaway, "No \(role.name) film study yet.")
                XCTAssertNil(filed.scoutingBrief(for: role, observer: club).strength)
            }
            if studied.name == protection.name {
                XCTAssertEqual(filed.scoutingEstimate(observer: club, role: roles[1]).confidence, confidence)
            }
        }
    }

    func testRoleBriefUsesOnlyFiledRoleEvidenceAcrossPositions() throws {
        var career = Career(seed: 6026)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let board = try XCTUnwrap(career.draft).board
        var seen = Set<Position>()
        var foundMixed = false, foundPassSet = false, foundRiskyTackle = false
        for prospect in board {
            for role in PlayerRole.options(at: prospect.athlete.position) {
                let unstudied = prospect.scoutingBrief(for: role, observer: club)
                XCTAssertEqual(unstudied.takeaway, "No film study yet.")
                XCTAssertNil(unstudied.strength)
                XCTAssertNil(unstudied.concern)
                XCTAssertTrue(unstudied.question?.hasPrefix("Can he ") == true)
                XCTAssertTrue(unstudied.source.contains(prospect.school))
                guard let file = prospect.assignment(for: role), file.reps > 0 else { continue }
                var game = career
                try game.scout(prospect.id, method: .film, roleName: role.name)
                let scouted = try XCTUnwrap(game.draft?.board.first { $0.id == prospect.id })
                let brief = scouted.scoutingBrief(for: role, observer: club)
                let visit = try XCTUnwrap(scouted.visits.first)
                XCTAssertTrue(brief.source.contains(visit.source) && brief.source.contains(visit.dateLabel))
                XCTAssertFalse(brief.takeaway.contains(where: { $0.isNumber }))
                XCTAssertLessThanOrEqual(brief.takeaway.count, 85)
                XCTAssertLessThanOrEqual(brief.takeaway.filter { $0 == "." }.count, 2)
                if (file.linebackerRuns?.contacts ?? file.reps) < 8 {
                    // A back with few pickups on film is told as such; other thin samples are framed as a question.
                    let fewPickups = file.backfieldProtection != nil && brief.takeaway == "Few pass-protection pickups on film."
                    XCTAssertTrue(fewPickups || (brief.takeaway.hasPrefix("Can he ") && brief.takeaway.hasSuffix("?")), brief.takeaway)
                }
                if let alternate = PlayerRole.options(at: prospect.athlete.position).first(where: { $0.name != role.name }) {
                    let other = scouted.scoutingBrief(for: alternate, observer: club)
                    XCTAssertNil(other.strength)
                    XCTAssertNil(other.concern)
                    XCTAssertTrue(other.source.contains(prospect.school))
                }
                if let strength = brief.strength, let concern = brief.concern, [.wr, .lb].contains(prospect.athlete.position), !foundMixed {
                    print("Mixed scouting brief · \(prospect.athlete.name) · \(brief.takeaway) · \(role.name) · \(strength) · \(concern) · \(brief.source)")
                    foundMixed = true
                }
                if role.name == "Pass protector" {
                    XCTAssertEqual(brief.question, "How often did a lost set lead to a sack?")
                    if prospect.athlete.position == .ot, let strength = brief.strength, !foundPassSet {
                        XCTAssertTrue(strength.hasPrefix("Projects to ") && strength.contains("unassisted pass sets") && !strength.contains("sacks allowed"))
                        print("Tackle strength · \(prospect.athlete.name) · \(brief.takeaway) · \(strength) · \(brief.source)")
                        foundPassSet = true
                    }
                    if prospect.athlete.position == .ot, let concern = brief.concern, !foundRiskyTackle {
                        XCTAssertTrue(concern.hasPrefix("May struggle to ") && concern.contains("unassisted pass sets"))
                        print("Tackle concern · \(prospect.athlete.name) · \(brief.takeaway) · \(concern) · \(brief.source)")
                        foundRiskyTackle = true
                    }
                }
                seen.insert(prospect.athlete.position)
            }
            if seen == Set(Position.allCases) && foundMixed && foundPassSet && foundRiskyTackle { break }
        }
        XCTAssertEqual(seen, Set(Position.allCases))
        XCTAssertTrue(foundMixed && foundPassSet && foundRiskyTackle)
    }
}
