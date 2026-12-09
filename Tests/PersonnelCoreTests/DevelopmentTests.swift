import XCTest
@testable import PersonnelCore

final class DevelopmentTests: XCTestCase {
    func testTightEndLearnsFromEvaluatedSecondReadsEvenWithoutAThrow() throws {
        let game = Career(seed: 94211)
        var player = try XCTUnwrap(game.clubs[0].depth(at: .te).first)
        player.age = 23
        player.skills = Skills(power: 72, speed: 72, technique: 72, awareness: 72, hands: 72, stamina: 72)
        // Room below his ceiling, so the extra reads are not lost to it (#251).
        player.ceiling = Skills(power: 85, speed: 85, technique: 85, awareness: 85, hands: 85, stamina: 85)
        var film = FilmCounts()
        film.firstReads = 15
        film.assignments = ProAssignments()
        var old = PlayerLine()
        old.snaps = 370
        old.specialSnaps = 100
        old.film = film
        XCTAssertEqual(DevelopmentWork.assignment(.te, old).count, 15)
        var charted = old
        charted.film?.assignments?.secondRoutes = SecondRouteWork(reads: 6, openings: 2)
        XCTAssertEqual(DevelopmentWork.assignment(.te, charted).count, 21)
        XCTAssertEqual(DevelopmentWork.assignment(.te, charted).description, "first- and second-read routes")
        var plan = game.clubs[0].plan
        plan.extraProtection = 0.20
        func trained(_ line: PlayerLine, local: PlayerLine) -> Skills {
            var result = player, random = RandomSource(seed: 94211)
            DevelopmentWork.train(&result, season: line, local: local, plan: plan, coach: nil,
                                  shareAway: 0, recovering: false, random: &random)
            return result.skills
        }
        let before = trained(old, local: old), after = trained(charted, local: charted)
        XCTAssertGreaterThan(after.hands, before.hands)
        XCTAssertEqual(trained(charted, local: old), before)
        old.snaps = 1100
        charted.snaps = 1100
        XCTAssertEqual(trained(old, local: old), trained(charted, local: charted))
    }

    func testReleasedPlayersKeepAFormerTeachersReviewEvenWithoutGameSnaps() throws {
        var season = Career(seed: 90652)
        let club = try XCTUnwrap(season.openings.first)
        try season.acceptJob(club)
        let pupils = Array(season.clubs[club].players.filter { $0.age < 27 && $0.position == .edge }.prefix(2))
        XCTAssertEqual(pupils.count, 2)
        let played = try XCTUnwrap(pupils.first), reserve = try XCTUnwrap(pupils.last)
        let unsigned = try XCTUnwrap(season.market?.freeAgents.first { $0.age < 27 })
        var film = PlayerLine()
        film.snaps = 84
        film.specialSnaps = 35
        season.statistics = [played.id: film]
        season.teamStatistics = [club: [played.id: film]]
        season.playerHistory = [played.id: [PlayerSeason(year: season.year, club: club, line: film)]]
        season.market?.trainingThisSeason = TrainingAttendance(year: season.year, observedWeeks: 18,
                                                              unsignedWeeks: [unsigned.id: 18])
        for _ in 0..<18 { season.recordInstructionWeek() }
        season.week = 23
        season.market?.phase = .review
        var retained = season
        season.clubs[club].players.removeAll { [played.id, reserve.id].contains($0.id) }
        season.market?.freeAgents.append(contentsOf: pupils)
        try retained.openRetention()
        try season.openRetention()
        for pupil in pupils {
            let playedSeason = try XCTUnwrap(season.priorSeasons(pupil.id).last)
            let report = try XCTUnwrap(playedSeason.development)
            XCTAssertEqual(report, retained.priorSeasons(pupil.id).last?.development)
            XCTAssertEqual(report.clubReps, pupil.id == played.id ? 49 : 0)
            XCTAssertEqual(report.club, club)
            XCTAssertFalse(report.observations(at: pupil.position, observer: club).isEmpty)
            XCTAssertTrue(report.observations(at: pupil.position, observer: (club + 1) % 32).isEmpty)
            XCTAssertEqual(season.market?.freeAgents.first { $0.id == pupil.id },
                           retained.clubs[club].players.first { $0.id == pupil.id })
        }
        XCTAssertTrue(season.priorSeasons(unsigned.id).isEmpty)
    }

    func testReviewUsesTheSamePlayerDrawsAcrossDepthMovesAndSaveVersions() throws {
        var season = Career(seed: 90652)
        let club = try XCTUnwrap(season.openings.first)
        try season.acceptJob(club)
        season.week = 23
        season.market?.phase = .review
        let tackle = try XCTUnwrap(season.clubs[club].depth(at: .ot).first)
        for seed in [season.developmentSeed, nil] {
            season.developmentSeed = seed
            var unchanged = season
            let data = try PropertyListEncoder().encode(season)
            var moved = try PropertyListDecoder().decode(Career.self, from: data)
            moved.moveOnDepthChart(tackle.id, to: 1, for: club)
            _ = moved.random.next()
            try unchanged.openRetention()
            try moved.openRetention()
            XCTAssertNotNil(moved.developmentSeed)
            XCTAssertEqual(moved.developmentSeed, unchanged.developmentSeed)
            XCTAssertEqual(moved.retirees?.sorted { $0.id < $1.id }, unchanged.retirees?.sorted { $0.id < $1.id })
            XCTAssertEqual(moved.playerHistory, unchanged.playerHistory)
            XCTAssertEqual(moved.market?.contracts, unchanged.market?.contracts)
            XCTAssertEqual(moved.market?.freeAgents, unchanged.market?.freeAgents)
            for id in season.clubs.indices {
                XCTAssertEqual(unchanged.clubs[id].players.sorted { $0.id < $1.id },
                               moved.clubs[id].players.sorted { $0.id < $1.id })
            }
        }
    }

    func testAVeteransRetirementDependsOnPositionAndTimeBetweenJobs() throws {
        let game = Career(seed: 622)
        var qb = try XCTUnwrap(game.clubs[0].depth(at: .qb).first)
        qb.age = 37
        qb.skills = Skills(power: 86, speed: 68, technique: 90, awareness: 94, hands: 66, stamina: 78)
        var back = qb
        // A star by any read. The fringe term never applies to him.
        func chance(_ player: Athlete, _ away: Double) -> Double {
            // He lost his job: a veteran no club played. A star who still starts is covered in RetirementStandingTests.
            DevelopmentWork.retirementChance(player, shareAway: away, fieldSnaps: 0, standing: player.grade)
        }
        back.position = .rb
        let playedAllYear = TrainingAttendance(year: game.year, observedWeeks: 18)
        let beforeCut = TrainingAttendance.shareAway(playedAllYear, player: qb, line: PlayerLine(), signed: true)
        let afterCut = TrainingAttendance.shareAway(playedAllYear, player: qb, line: PlayerLine(), signed: false)
        XCTAssertEqual(chance(qb, beforeCut), 0.12, accuracy: 0.00001)
        XCTAssertEqual(chance(qb, afterCut), chance(qb, beforeCut))
        let waiting = chance(qb, 1)
        XCTAssertGreaterThan(waiting, chance(qb, 0.5))
        XCTAssertLessThan(waiting, 1)
        XCTAssertGreaterThan(chance(back, 1), waiting)
        qb.age = 45
        XCTAssertEqual(chance(qb, 0), 1)
    }

    func testComebackPricingUsesDatedReceiverFilmUntilNewTargetsReplaceIt() throws {
        var game = Career(seed: 637)
        let club = game.openings[0]
        let previousEmployer = (club + 1) % game.clubs.count
        let receiver = try XCTUnwrap(game.clubs[club].depth(at: .wr).first)
        game.market?.phase = .freeAgency
        func season(_ yearsAgo: Int, catches: Int, targets: Int, yards: Int) -> PlayerSeason {
            var line = PlayerLine()
            line.snaps = targets * 6
            line.targets = targets
            line.catches = catches
            line.receivingYards = yards
            return PlayerSeason(year: game.year - yearsAgo, club: previousEmployer, line: line)
        }
        let older = season(2, catches: 75, targets: 95, yards: 1400)
        let recent = season(1, catches: 75, targets: 95, yards: 1400)
        let cameo = season(1, catches: 0, targets: 1, yards: 0)
        let poor = season(1, catches: 25, targets: 95, yards: 300)
        var teams = PlayerLine()
        teams.snaps = 150
        teams.specialSnaps = 150
        game.market?.lastSeason[receiver.id] = teams
        func grade(_ history: [PlayerSeason]) -> Valuation {
            game.playerHistory = [receiver.id: history]
            return game.evaluation(of: receiver, for: club)
        }
        let neutral = grade([]), good = grade([recent]), bad = grade([poor])
        XCTAssertGreaterThan(good.estimate, neutral.estimate)
        XCTAssertLessThan(bad.estimate, neutral.estimate)
        // Match the scout's position-snap evidence while varying the production on that film.
        let olderPoor = season(2, catches: 25, targets: 95, yards: 300)
        XCTAssertEqual(grade([older, cameo]).projectedGrade - grade([olderPoor, cameo]).projectedGrade,
                       (good.projectedGrade - bad.projectedGrade) / 2, accuracy: 0.00001)
        XCTAssertTrue(grade([older, cameo]).evidence.contains("Earlier \(older.year) film"))
        XCTAssertTrue(grade([recent]).evidence.contains("75 catches on 95 targets"))
        let expired = season(4, catches: 75, targets: 95, yards: 1400)
        let expiredPoor = season(4, catches: 25, targets: 95, yards: 300)
        XCTAssertEqual(grade([expired]), grade([expiredPoor]))
        XCTAssertNil(grade([expired]).earlierFilmYear)
        game.market?.lastSeason[receiver.id] = poor.line
        XCTAssertEqual(grade([recent]), grade([poor]))
        XCTAssertNil(grade([recent]).earlierFilmYear)
        XCTAssertEqual(grade([season(0, catches: 75, targets: 95, yards: 1400)]), grade([]))
    }

    func testIndependentPreparationCanHelpAYoungPlayerAndPhysicalSkillsStillAge() throws {
        let game = Career(seed: 812)
        let template = try XCTUnwrap(game.clubs[0].depth(at: .wr).first)
        var film = PlayerLine()
        film.snaps = 640
        film.targets = 75
        func trained(age: Int, seed: UInt64, away: Double = 1, injured: Bool = false, line: PlayerLine = PlayerLine()) -> Athlete {
            var player = template, random = RandomSource(seed: seed)
            player.age = age
            player.skills = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 70)
            // Room to grow everywhere, so the template's own ceiling never caps the preparation being tested.
            player.ceiling = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
            DevelopmentWork.train(&player, season: line, local: line, plan: nil, coach: nil,
                                  shareAway: away, recovering: injured, random: &random)
            return player
        }
        let young = (1...64).map { trained(age: 24, seed: $0) }
        XCTAssertTrue(young.contains { $0.skills.technique > 70 && $0.skills.stamina > 70 })
        XCTAssertTrue(young.contains { $0.skills.technique < 70 && $0.skills.stamina < 70 })
        for seed: UInt64 in 1...64 {
            let idle = trained(age: 24, seed: seed)
            XCTAssertEqual(idle.style, template.style)
            XCTAssertLessThan(trained(age: 34, seed: seed).skills.speed, idle.skills.speed)
            XCTAssertLessThan(trained(age: 24, seed: seed, injured: true).skills.stamina, idle.skills.stamina)
            let midseasonCut = trained(age: 24, seed: seed, away: 0.25, line: film)
            XCTAssertGreaterThan(midseasonCut.skills.hands, idle.skills.hands)
            XCTAssertGreaterThan(midseasonCut.skills.awareness, idle.skills.awareness)
        }
    }

    func testUnsignedWeeksFollowWeeklyRosterMovesAndSurviveSaveAndSpring() throws {
        var game = Career(seed: 6041)
        let club = game.openings[0]
        try game.acceptJob(club)
        var expected: [Int: Int] = [:]
        while !game.seasonEnded {
            if game.week == 9 {
                let veteran = try XCTUnwrap(game.clubs[club].players.first { $0.age >= 28 })
                try game.release(veteran.id)
            }
            let week = game.week
            try game.advanceWeek()
            if week <= 18 {
                for player in game.market!.freeAgents { expected[player.id, default: 0] += 1 }
                for waiver in game.market!.reserves?.waivers ?? [] { expected[waiver.id, default: 0] += 1 }
            }
            if week == 9 {
                let data = try PropertyListEncoder().encode(game)
                game = try PropertyListDecoder().decode(Career.self, from: data)
            }
        }
        let attendance = try XCTUnwrap(game.market?.trainingThisSeason)
        XCTAssertEqual(attendance.observedWeeks, 18)
        XCTAssertEqual(attendance.unsignedWeeks, expected)
        let idle = try XCTUnwrap(game.market?.freeAgents.first { expected[$0.id] == 18 && $0.age <= 25 })
        XCTAssertTrue(expected.values.contains { $0 > 0 && $0 < 18 })
        let skillBefore = idle.skills
        let valueBefore = game.evaluation(of: idle, for: club)
        try game.openRetention()
        let older = try XCTUnwrap(game.market?.freeAgents.first { $0.id == idle.id })
        XCTAssertNotEqual(older.skills, skillBefore)
        XCTAssertEqual(older.age, idle.age + 1)
        XCTAssertEqual(older.style, idle.style)
        XCTAssertEqual(game.market?.lastTrainingSeason, attendance)
        XCTAssertNil(game.market?.trainingThisSeason)
        XCTAssertNil(game.playerHistory?[idle.id]?.last)
        let report = game.evaluation(of: older, for: club)
        XCTAssertTrue(report.evidence.contains("18 of 18 recorded regular-season weeks between teams in \(game.year)"))
        XCTAssertTrue(report.evidence.contains("No regular-season snaps on file."))
        XCTAssertTrue(valueBefore.evidence.contains("18 of 18 recorded regular-season weeks between teams in \(game.year)"))
        XCTAssertThrowsError(try game.openRetention())
        XCTAssertEqual(game.market?.freeAgents.first { $0.id == idle.id }, older)
    }

    func testMissingAttendanceUsesExistingWorkWithoutManufacturingASeasonRecord() throws {
        let game = Career(seed: 471)
        let player = try XCTUnwrap(game.clubs[0].depth(at: .wr).first)
        var film = PlayerLine()
        film.snaps = 600
        XCTAssertEqual(TrainingAttendance.shareAway(nil, player: player, line: film, signed: false), 0)
        XCTAssertEqual(TrainingAttendance.shareAway(nil, player: player, line: PlayerLine(), signed: false), 1)
        let partial = TrainingAttendance(year: game.year, observedWeeks: 4, unsignedWeeks: [player.id: 3])
        XCTAssertEqual(TrainingAttendance.shareAway(partial, player: player, line: film, signed: false), 3.0 / 18)
        XCTAssertEqual(TrainingAttendance.shareAway(partial, player: player, line: PlayerLine(), signed: false), 17.0 / 18)
        XCTAssertEqual(TrainingAttendance.shareAway(partial, player: player, line: PlayerLine(), signed: true), 3.0 / 18)
    }

    func testFieldPositionMattersToThePunterMarket() throws {
        let club = Career(seed: 8102).clubs[0]
        let player = try XCTUnwrap(club.depth(at: .p).first)
        func estimate(net: Int, expectation: Int) -> Int {
            var line = PlayerLine()
            line.snaps = 64
            line.punting = PuntingLine(punts: 64, yards: 2900, net: net, insideTwenty: 16, expectedNet: expectation)
            return Evaluation.value(player, to: club, line: line, cap: LeagueMarket.standardCap).estimate
        }
        XCTAssertGreaterThan(estimate(net: 2500, expectation: 2300), estimate(net: 2000, expectation: 2300))
        XCTAssertEqual(estimate(net: 1800, expectation: 1700), estimate(net: 2500, expectation: 2400))
    }

    func testPocketTimingLearnsFromLocalReadsWhilePreservingTheQuarterbacksStyle() throws {
        let game = Career(seed: 611), club = game.clubs[0]
        var qb = try XCTUnwrap(club.depth(at: .qb).first)
        qb.style.patience = 0.5
        qb.age = 23
        func chart(_ clean: Int, _ interrupted: Int, count: Int = 90) -> PlayerLine {
            var line = PlayerLine(), film = FilmCounts(), work = ProAssignments()
            let timing = PocketTimingSample(reads: count, cleanWindows: clean, interrupted: interrupted)
            work.progressions = ProgressionWork(decisions: count, secondThrows: clean, pressures: interrupted, timing: timing)
            film.assignments = work
            line.film = film
            line.snaps = 710
            line.attempts = 440
            return line
        }
        let available = chart(62, 6), squeezed = chart(6, 45)
        func review(_ start: Athlete, _ local: PlayerLine, recovering: Bool = false) -> (Athlete, DevelopmentReview) {
            var p = start, random = RandomSource(seed: 83)
            let review = DevelopmentWork.progress(&p, season: available, local: local, club: club.id, plan: club.plan, coach: nil,
                                                  onPracticeSquad: false, recovering: recovering, random: &random)
            return (p, review)
        }
        let (patient, positive) = review(qb, available), (quick, negative) = review(qb, squeezed)
        XCTAssertGreaterThan(patient.style.patience, qb.style.patience)
        XCTAssertLessThan(quick.style.patience, qb.style.patience)
        XCTAssertEqual(positive.waitsLonger, true)
        XCTAssertEqual(negative.waitsLonger, false)
        XCTAssertLessThan(review(qb, available, recovering: true).0.style.patience, patient.style.patience)
        XCTAssertEqual(patient.skills, quick.skills)
        XCTAssertEqual(review(qb, chart(6, 0, count: 7)).0.style.patience, qb.style.patience)
        XCTAssertEqual(review(qb, PlayerLine()).0.style.patience, qb.style.patience)

        var legacy = available
        legacy.film?.assignments?.progressions?.timing = nil
        XCTAssertEqual(review(qb, legacy).0.style.patience, qb.style.patience)
        legacy.film?.assignments?.add(try XCTUnwrap(chart(4, 0, count: 4).film?.assignments))
        XCTAssertEqual(legacy.film?.assignments?.progressions?.timing?.reads, 4)
        XCTAssertEqual(review(qb, legacy).0.style.patience, qb.style.patience)

        var veteran = qb
        for _ in 0..<25 { veteran = review(veteran, available).0 }
        XCTAssertLessThanOrEqual(veteran.style.patience, 0.68)
        XCTAssertLessThan(review(veteran, squeezed).0.style.patience, veteran.style.patience)
        XCTAssertEqual(try JSONDecoder().decode(Athlete.self, from: JSONEncoder().encode(veteran)), veteran)
        let history = PlayerSeason(year: 2026, club: 1, line: available, splits: [club.id: squeezed], development: negative)
        XCTAssertTrue(history.developmentNotes(at: .qb, observer: club.id).contains { $0.contains("45 cut short") })
        XCTAssertFalse(history.developmentNotes(at: .qb, observer: 1).contains { $0.contains("Pocket timing") })
        XCTAssertFalse(history.developmentNotes(at: .qb, observer: 1).contains { $0.contains("45 cut short") })
    }

    func testDifferentAssignmentsTeachDifferentThingsWithoutChangingDraftFile() throws {
        var game = Career(seed: 8102)
        let club = game.openings[0]
        try game.acceptJob(club)
        let prospect = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .qb })
        var original = prospect.athlete
        original.skills = Skills(power: 65, speed: 65, technique: 65, awareness: 65, hands: 65, stamina: 65)
        let coach = game.staffMember(.development, club: club)
        var line = PlayerLine()
        line.snaps = 840
        line.attempts = 512
        line.sacksTaken = 35
        var plan = game.clubs[club].plan
        plan.offense = .protected
        func review(_ plan: StaffPlan, local: PlayerLine) -> (Athlete, DevelopmentReview) {
            var p = original, rng = RandomSource(seed: 230)
            let report = DevelopmentWork.progress(&p, season: line, local: local, club: club, plan: plan, coach: coach,
                                                  onPracticeSquad: false, recovering: false, random: &rng)
            return (p, report)
        }
        let vertical = review(plan, local: line)
        plan.offense = .zone
        let timing = review(plan, local: line), traded = review(plan, local: PlayerLine())
        XCTAssertGreaterThan(vertical.0.skills.power, timing.0.skills.power)
        XCTAssertGreaterThan(timing.0.skills.awareness, vertical.0.skills.awareness)
        XCTAssertGreaterThan(timing.0.skills.awareness, traded.0.skills.awareness)
        XCTAssertEqual(traded.0.style.vertical, original.style.vertical)
        let season = PlayerSeason(year: game.year, club: club, line: line, development: timing.1)
        XCTAssertTrue(season.developmentNotes(at: .qb, observer: club).contains { $0.contains("timing passer") })
        let rivalNotes = season.developmentNotes(at: .qb, observer: (club + 1) % 32)
        XCTAssertEqual(rivalNotes, ["547 pass attempts and sacks on season film."])
        XCTAssertEqual(game.draft?.board.first { $0.id == prospect.id }, prospect)
    }

    func testPracticeAndSpecialTeamsDoNotCountAsStartingOffensiveSnaps() throws {
        var game = Career(seed: 8180)
        let club = game.openings[0]
        try game.acceptJob(club)
        var p = try XCTUnwrap(game.clubs[club].depth(at: .wr).last)
        var special = PlayerLine()
        special.snaps = 220
        special.specialSnaps = 220
        var normal = special
        normal.specialSnaps = 0
        normal.targets = 58
        p.age = 23
        func train(_ line: PlayerLine, recovering: Bool) -> (Athlete, DevelopmentReview) {
            var copy = p, rng = RandomSource(seed: 419)
            let report = DevelopmentWork.progress(&copy, season: line, local: line, club: club, plan: game.clubs[club].plan,
                                                  coach: nil, onPracticeSquad: false, recovering: recovering, random: &rng)
            return (copy, report)
        }
        let gunner = train(special, recovering: false), starter = train(normal, recovering: false)
        XCTAssertGreaterThan(starter.0.skills.hands, gunner.0.skills.hands)
        XCTAssertGreaterThan(starter.0.skills.awareness, gunner.0.skills.awareness)
        XCTAssertGreaterThan(starter.0.skills.technique, train(normal, recovering: true).0.skills.technique)
        let safety = try XCTUnwrap(game.clubs[club].depth(at: .s).first)
        var mixed = PlayerLine()
        mixed.snaps = 451
        mixed.specialSnaps = 412
        let offer = Evaluation.value(safety, to: game.clubs[club], line: mixed, cap: LeagueMarket.standardCap)
        XCTAssertTrue(offer.evidence.contains("39 snaps at S · 412 on special teams"))
        let archived = PlayerSeason(year: game.year, club: club, line: special, development: gunner.1)
        XCTAssertTrue(archived.developmentNotes(at: .wr, observer: club).contains { $0.contains("220 of 220") })
    }
}
