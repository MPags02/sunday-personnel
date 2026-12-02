import XCTest
@testable import PersonnelCore

final class ProspectScoutingBriefTests: XCTestCase {
    func testACrossCheckCanTipAProjectionWithoutBecomingAnObservedCollegeWin() throws {
        var base = Career(seed: 85391)
        let club = try XCTUnwrap(base.openings.first)
        try base.acceptJob(club)
        for (name, roleName, method, sample) in [("Lorenzo Fields", "Field stretcher", ScoutMethod.workout, "41/68"),
                                                  ("Tariq Blake", "Zone coverage", .interview, "10/15")] {
            var career = base
            let index = try XCTUnwrap(career.draft?.board.firstIndex { $0.athlete.name == name })
            let prospect = try XCTUnwrap(career.draft?.board[index])
            let role = try XCTUnwrap(PlayerRole.options(at: prospect.athlete.position).first { $0.name == roleName })
            try career.scout(prospect.id, method: .film, roleName: roleName)
            let film = try XCTUnwrap(career.draft?.board[index])
            XCTAssertTrue(film.scoutingBrief(for: role, observer: club).takeaway.hasSuffix("?"))
            try career.scout(prospect.id, method: method)
            let mixed = try XCTUnwrap(career.draft?.board[index])
            let brief = mixed.scoutingBrief(for: role, observer: club)
            let source = method == .workout ? "workout" : "interview"
            XCTAssertTrue(brief.takeaway.contains(source), brief.takeaway)
            XCTAssertTrue(brief.takeaway.contains("suggests"), brief.takeaway)
            XCTAssertFalse(brief.takeaway.contains(where: { $0.isNumber }))
            let detail = try XCTUnwrap(brief.strength)
            XCTAssertTrue(detail.contains(sample) && detail.contains(source), detail)
            XCTAssertEqual(mixed.collegeAssignments, film.collegeAssignments)
            let saved = try JSONDecoder().decode(Prospect.self, from: JSONEncoder().encode(mixed))
            XCTAssertEqual(saved.scoutingBrief(for: role, observer: club), brief)
        }

        var mixed = base
        let guardIndex = try XCTUnwrap(mixed.draft?.board.firstIndex { $0.athlete.name == "Dante Clay" })
        let guardFile = try XCTUnwrap(mixed.draft?.board[guardIndex])
        let movement = PlayerRole.options(at: guardFile.athlete.position)[1]
        try mixed.scout(guardFile.id, method: .film, roleName: movement.name)
        try mixed.scout(guardFile.id, method: .workout)
        let mixedBrief = try XCTUnwrap(mixed.draft?.board[guardIndex]).scoutingBrief(for: movement, observer: club)
        XCTAssertNotNil(mixedBrief.strength)
        XCTAssertNotNil(mixedBrief.concern)
        XCTAssertTrue(mixedBrief.takeaway.contains("Workout"), mixedBrief.takeaway)
        XCTAssertTrue(mixedBrief.takeaway.contains("late on outside runs"), mixedBrief.takeaway)
        XCTAssertLessThanOrEqual(mixedBrief.takeaway.count, 85)

        let index = try XCTUnwrap(base.draft?.board.firstIndex { $0.athlete.name == "Matthew Burke" })
        let blocker = try XCTUnwrap(base.draft?.board[index])
        let role = PlayerRole.options(at: .ot)[0]
        try base.scout(blocker.id, method: .film, roleName: role.name)
        let supported = try XCTUnwrap(base.draft?.board[index]).scoutingBrief(for: role, observer: club).takeaway
        XCTAssertEqual(supported, "Holds up alone as a pass blocker.")
        try base.scout(blocker.id, method: .interview)
        XCTAssertEqual(try XCTUnwrap(base.draft?.board[index]).scoutingBrief(for: role, observer: club).takeaway, supported)
    }

    func testAConflictingWorkoutAndFilmReadingKeepTheirOwnEvidence() throws {
        var game = Career(seed: 87037)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let index = try XCTUnwrap(game.draft?.board.firstIndex { $0.athlete.name == "Darius Logan" })
        let player = try XCTUnwrap(game.draft?.board[index])
        let role = PlayerRole.options(at: .c)[1]
        var conflicting = game
        try game.scout(player.id, method: .film, roleName: role.name)
        try game.scout(player.id, method: .workout)
        let file = try XCTUnwrap(game.draft?.board[index])
        let read = file.scoutingBrief(for: role, observer: club)
        XCTAssertEqual(read.takeaway, "Keeps the running lane open. Check his movement speed.")
        let mixed = try XCTUnwrap(read.concern)
        XCTAssertTrue(mixed.contains("workout movement speed 35–51"))
        XCTAssertTrue(mixed.contains("6/8 reach blocks"))
        XCTAssertTrue(read.source.contains("Game film") && read.source.contains("Position workout"))

        // Logan's six positive cues in eight reps are compatible with a slow workout.
        // Give this second scout a genuinely contrary chart; retain the same player and test.
        let chart = try XCTUnwrap(player.collegeAssignments?.firstIndex { $0.roleName == role.name })
        conflicting.draft?.board[index].collegeAssignments?[chart] = CollegeAssignment(
            roleName: role.name, unit: "reach blocks", reps: 13, wins: 12, primaryWins: 12, supportingWins: 13)
        try conflicting.scout(player.id, method: .film, roleName: role.name)
        try conflicting.scout(player.id, method: .workout)
        let counter = try XCTUnwrap(conflicting.draft?.board[index]).scoutingBrief(for: role, observer: club)
        XCTAssertTrue(counter.takeaway.contains("Scouts disagree on his movement speed."), counter.takeaway)
        XCTAssertTrue(counter.concern?.contains("12/13 reach blocks") == true)
        XCTAssertTrue(counter.concern?.contains("workout movement speed 35–51") == true)
    }

    func testSoloPassReportUsesOnlyAFiledWorkoutForWideSpeedOrAFirmAnchor() throws {
        for wins in [0, 360] {
            let full = CollegeAssignment(roleName: "Pass protector", unit: "unassisted pass sets", reps: 360,
                                         wins: wins, primaryWins: wins, supportingWins: wins)
            XCTAssertFalse(full.limitedSoloSets)
        }
        var base = Career(seed: 94827)
        let club = try XCTUnwrap(base.openings.first)
        try base.acceptJob(club)
        var jobs = Set<String>()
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
        XCTAssertEqual(jobs, ["edge-strong", "edge-weak", "inside-strong", "inside-weak"])
    }

    func testAnOutsideSetUsesTheFiledAnchorWhenTheTacklesFeetAreStillUncertain() throws {
        var game = Career(seed: 106724)
        let club = 2
        try game.acceptJob(club)
        let role = PlayerRole.options(at: .ot)[0]
        let id = try XCTUnwrap(game.draft?.board.first { $0.athlete.name == "Russell Dennis" }).id
        try game.scout(id, method: .film, roleName: role.name)
        let untested = try XCTUnwrap(game.draft?.board.first { $0.id == id })
        XCTAssertFalse(untested.scoutingBrief(for: role, observer: club).source.contains("Position workout"))
        try game.scout(id, method: .workout)
        let filed = try XCTUnwrap(game.draft?.board.first { $0.id == id })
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
                    XCTAssertTrue(brief.takeaway.hasPrefix("Can he ") && brief.takeaway.hasSuffix("?"))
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
