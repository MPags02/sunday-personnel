import XCTest
@testable import PersonnelCore

/// Hidden ceilings, development toward them, mentors and each club's potential read (#118).
final class PlayerPotentialTests: XCTestCase {
    private func starterLine(snaps: Int) -> PlayerLine {
        var line = PlayerLine()
        line.snaps = snaps
        return line
    }

    private func youngPlayer(_ game: Career, at position: Position) throws -> Athlete {
        var player = try XCTUnwrap(game.clubs.flatMap(\.players).first { $0.position == position })
        player.age = 21
        player.skills = Skills(power: 60, speed: 62, technique: 58, awareness: 56, hands: 60, stamina: 64)
        player.ceiling = Skills(power: 70, speed: 64, technique: 82, awareness: 84, hands: 70, stamina: 70)
        return player
    }

    private func develop(_ start: Athlete, plan: StaffPlan, line: PlayerLine, seasons: Int, mentor: Double = 0,
                         shareAway: Double = 0, seed: UInt64 = 118) -> Athlete {
        var player = start
        for season in 0..<seasons {
            player.age += 1
            var random = RandomSource(seed: seed &+ UInt64(season))
            DevelopmentWork.train(&player, season: line, local: line, plan: plan, coach: nil, shareAway: shareAway,
                                  recovering: false, mentor: mentor, random: &random)
        }
        return player
    }

    private let keys: [WritableKeyPath<Skills, Double>] = [\.power, \.speed, \.technique, \.awareness, \.hands, \.stamina]

    func testNoSkillEverPassesItsCeilingAndAStarterClosesMostOfTheRoom() throws {
        let game = Career(seed: 11801)
        for position in [Position.qb, .ot, .cb] {
            let start = try youngPlayer(game, at: position)
            let plan = game.clubs[0].plan
            var player = start
            for season in 0..<10 {
                player = develop(player, plan: plan, line: starterLine(snaps: 1_000), seasons: 1, mentor: 0.1, seed: 7 &+ UInt64(season))
                let ceiling = try XCTUnwrap(player.ceiling)
                for key in keys { XCTAssertLessThanOrEqual(player.skills[keyPath: key], ceiling[keyPath: key] + 1e-9) }
            }
            let grown = develop(start, plan: plan, line: starterLine(snaps: 1_000), seasons: 4)
            let ceilingGrade = start.ceiling!.grade(at: position), room = ceilingGrade - start.skills.grade(at: position)
            XCTAssertGreaterThan(grown.skills.grade(at: position) - start.skills.grade(at: position), room * 0.4, "\(position)")
        }
    }

    func testAPlayerWhoNeverPlaysGrowsSlowlyAndAMentorHelpsHimMost() throws {
        let game = Career(seed: 11802)
        let start = try youngPlayer(game, at: .og)
        let plan = game.clubs[0].plan
        let benched = develop(start, plan: plan, line: PlayerLine(), seasons: 4)
        let mentored = develop(start, plan: plan, line: PlayerLine(), seasons: 4, mentor: 0.1)
        let starter = develop(start, plan: plan, line: starterLine(snaps: 1_000), seasons: 4)
        let unsigned = develop(start, plan: plan, line: PlayerLine(), seasons: 4, mentor: 0.1, shareAway: 1)
        func gain(_ p: Athlete) -> Double { p.skills.grade(at: .og) - start.skills.grade(at: .og) }
        let room = start.ceiling!.grade(at: .og) - start.skills.grade(at: .og)
        XCTAssertLessThan(gain(benched), room * 0.35)
        XCTAssertGreaterThan(gain(mentored), gain(benched) + 1)
        XCTAssertGreaterThan(gain(starter), gain(benched) + 2)
        XCTAssertLessThan(gain(unsigned), gain(benched))
        // A mentor teaches recognition far more than strength.
        XCTAssertGreaterThan(mentored.skills.awareness - benched.skills.awareness, mentored.skills.power - benched.skills.power)
    }

    func testGrowthStopsAtTheDeclineAge() {
        XCTAssertEqual(DevelopmentWork.growthRate(age: 28, position: .cb, workload: 1, teaching: 1.2, preparation: 1,
                                                  practiceAccess: 1, shareAway: 0, mentor: 0.1), 0)
        XCTAssertGreaterThan(DevelopmentWork.growthRate(age: 28, position: .qb, workload: 1, teaching: 1, preparation: 0.5,
                                                        practiceAccess: 1, shareAway: 0, mentor: 0), 0)
        let young = DevelopmentWork.growthRate(age: 22, position: .cb, workload: 1, teaching: 1, preparation: 0.5,
                                               practiceAccess: 1, shareAway: 0, mentor: 0)
        let older = DevelopmentWork.growthRate(age: 26, position: .cb, workload: 1, teaching: 1, preparation: 0.5,
                                               practiceAccess: 1, shareAway: 0, mentor: 0)
        XCTAssertGreaterThan(young, older)
    }

    func testCeilingsAreDeterministicSitAboveCurrentSkillsAndLeaveTheSharedStreamAlone() throws {
        var game = Career(seed: 11803)
        let players = game.clubs.flatMap(\.players)
        XCTAssertTrue(players.allSatisfy { $0.ceiling != nil })
        for player in players {
            let ceiling = try XCTUnwrap(player.ceiling)
            for key in keys { XCTAssertGreaterThanOrEqual(ceiling[keyPath: key], player.skills[keyPath: key]) }
            var copy = player
            copy.ceiling = nil
            XCTAssertEqual(game.hiddenCeiling(of: copy), ceiling)
        }
        // Younger players have more room on average.
        func room(_ group: [Athlete]) -> Double {
            group.reduce(0) { $0 + $1.ceiling!.grade(at: $1.position) - Double($1.grade) } / Double(max(1, group.count))
        }
        XCTAssertGreaterThan(room(players.filter { $0.age <= 23 }), room(players.filter { $0.age >= 29 }) + 4)
        let before = game.random
        game.clubs[0].players[0].ceiling = nil
        game.assignCeilings()
        XCTAssertEqual(game.random, before)
        XCTAssertEqual(game.clubs[0].players[0].ceiling, players[0].ceiling)
    }

    func testAnOlderSaveWithoutCeilingsLoadsAndStoresTheCeilingItWasShown() throws {
        let game = Career(seed: 11804)
        var player = try XCTUnwrap(game.clubs[3].players.first)
        let data = try JSONEncoder().encode(player)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["ceiling"] = nil
        let legacy = try JSONDecoder().decode(Athlete.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(legacy.ceiling)
        XCTAssertEqual(legacy.skills, player.skills)
        var players = [legacy]
        Career.fillCeilings(&players, leagueSeed: game.leagueSeed)
        XCTAssertEqual(players[0].ceiling, game.hiddenCeiling(of: legacy))
        player.ceiling = nil
        XCTAssertEqual(game.hiddenCeiling(of: player), players[0].ceiling)
    }

    func testAMajorInjuryLowersOnlyPhysicalCeilings() throws {
        let game = Career(seed: 11805)
        var players = [try XCTUnwrap(game.clubs[1].players.first { $0.age < 25 })]
        let before = try XCTUnwrap(players[0].ceiling)
        let minor = InjuryRecord(year: game.year, week: 4, club: 1, expectedWeeks: 3, preseason: false)
        Career.lowerCeilings(&players, injuries: [players[0].id: [minor]], season: game.year, leagueSeed: game.leagueSeed)
        XCTAssertEqual(players[0].ceiling, before)
        let major = InjuryRecord(year: game.year, week: 4, club: 1, expectedWeeks: 14, preseason: false)
        Career.lowerCeilings(&players, injuries: [players[0].id: [major]], season: game.year - 1, leagueSeed: game.leagueSeed)
        XCTAssertEqual(players[0].ceiling, before, "An injury from another season is not counted again")
        Career.lowerCeilings(&players, injuries: [players[0].id: [major]], season: game.year, leagueSeed: game.leagueSeed)
        let after = try XCTUnwrap(players[0].ceiling)
        XCTAssertLessThan(after.speed, before.speed)
        XCTAssertLessThan(after.power, before.power)
        XCTAssertEqual(after.technique, before.technique)
        XCTAssertEqual(after.awareness, before.awareness)
        XCTAssertEqual(after.hands, before.hands)
    }

    func testMentoringFavorsVeteransAndFadesForStarsInTheirPrime() {
        let disposition = 50.0
        let star = Mentoring.rating(age: 31, standing: 91, declining: false, disposition: disposition)
        let journeyman = Mentoring.rating(age: 31, standing: 70, declining: false, disposition: disposition)
        let declining = Mentoring.rating(age: 31, standing: 91, declining: true, disposition: disposition)
        let rookie = Mentoring.rating(age: 22, standing: 70, declining: false, disposition: disposition)
        let oldStar = Mentoring.rating(age: 35, standing: 91, declining: false, disposition: disposition)
        XCTAssertLessThan(star, journeyman)
        XCTAssertGreaterThan(declining, star)
        XCTAssertGreaterThan(journeyman, rookie)
        XCTAssertGreaterThan(oldStar, star)
        XCTAssertEqual(Mentoring.strength(rating: 99, mentorGrade: 55), 0, "A mentor needs to be good himself")
        XCTAssertGreaterThan(Mentoring.strength(rating: 90, mentorGrade: 85), Mentoring.strength(rating: 40, mentorGrade: 85))
    }

    func testAClubPairsYoungPlayersWithAWillingVeteranAtTheirPosition() throws {
        let game = Career(seed: 11806)
        for club in game.clubs {
            for (playerID, pairing) in game.mentoring(on: club) {
                let player = try XCTUnwrap(club.players.first { $0.id == playerID })
                XCTAssertEqual(pairing.mentor.position, player.position)
                XCTAssertGreaterThanOrEqual(pairing.mentor.age - player.age, 4)
                XCTAssertGreaterThan(pairing.boost, 0)
                XCTAssertLessThanOrEqual(pairing.boost, 0.1)
            }
        }
        XCTAssertFalse(game.clubs.allSatisfy { game.mentoring(on: $0).isEmpty })
    }

    func testSharedVeteranReadsPreserveFullRosterAndDepartedPlayerPairings() throws {
        var game = Career(seed: 11806)
        var club = game.clubs[0]
        let firstLearner = try youngPlayer(game, at: .rb)
        var secondLearner = firstLearner, departed = firstLearner, earlyVeteran = firstLearner, lateVeteran = firstLearner
        secondLearner.id = 100_001
        secondLearner.age = 24
        departed.id = 100_002
        earlyVeteran.id = 100_003
        earlyVeteran.age = 27
        earlyVeteran.skills = Skills(power: 83, speed: 83, technique: 83, awareness: 83, hands: 83, stamina: 83)
        lateVeteran.id = 100_004
        lateVeteran.age = 33
        lateVeteran.skills = earlyVeteran.skills
        game.historyArchive.active = [lateVeteran.id: [
            PlayerSeason(year: game.year - 2, club: club.id, line: PlayerLine(), grade: 87),
            PlayerSeason(year: game.year - 1, club: club.id, line: PlayerLine(), grade: 83),
        ]]
        XCTAssertTrue(game.isDeclining(lateVeteran.id))
        club.players = [earlyVeteran, secondLearner, lateVeteran, firstLearner]

        let shared = game.mentoring(on: club)
        for learner in [firstLearner, secondLearner, departed] {
            var expected: (mentor: Athlete, boost: Double)?
            for veteran in club.players where Mentoring.isVeteranMentor(veteran, for: learner) {
                let rating = game.clubMentoringRating(of: veteran)
                let boost = Mentoring.strength(rating: rating, mentorGrade: veteran.grade)
                if boost > 0 && (expected == nil || boost > expected!.boost || (boost == expected!.boost && veteran.id < expected!.mentor.id)) {
                    expected = (veteran, boost)
                }
            }
            let expectedPair = try XCTUnwrap(expected)
            let individual = game.mentoring(on: club, for: [learner])
            XCTAssertEqual(Set(individual.keys), [learner.id])
            XCTAssertEqual(individual[learner.id]?.mentor, expectedPair.mentor)
            XCTAssertEqual(individual[learner.id]?.boost, expectedPair.boost)
            if learner.id != departed.id {
                XCTAssertEqual(shared[learner.id]?.mentor, expectedPair.mentor)
                XCTAssertEqual(shared[learner.id]?.boost, expectedPair.boost)
            }
        }
        XCTAssertNil(shared[departed.id])
        XCTAssertEqual(shared[secondLearner.id]?.mentor.id, lateVeteran.id)
    }

    func testDraftValuationReadsBracketTheCeilingMostOfTheTimeWithoutRevealingIt() throws {
        var inside = 0, total = 0
        for seed in [11807, 11808] as [UInt64] {
            let game = Career(seed: seed)
            for observer in [0, 9] {
                for club in game.clubs where club.id != observer {
                    for player in club.players where player.age <= 23 {
                        let current = game.staffGrade(of: player, for: observer)
                        let read = game.potentialRead(of: player, current: current, seasons: 0, observer: observer,
                                                      quality: game.proScoutQuality(for: player.position, club: observer))
                        XCTAssertFalse(read.peaked)
                        XCTAssertLessThanOrEqual(read.low, read.high)
                        let ceiling = Int(game.hiddenCeiling(of: player).grade(at: player.position).rounded())
                        if (read.low...read.high).contains(ceiling) { inside += 1 }
                        total += 1
                    }
                }
            }
        }
        let share = Double(inside) / Double(total)
        XCTAssertGreaterThan(share, 0.45)
        XCTAssertLessThan(share, 0.9, "The read must not simply reveal the ceiling")

        // A club knows its own players' current overall exactly, so only the ceiling estimate can miss.
        var ownInside = 0, ownTotal = 0, ownMiss = 0.0
        for seed in [11807, 11808] as [UInt64] {
            let game = Career(seed: seed)
            for club in game.clubs {
                for player in club.players where player.age <= 23 {
                    let read = game.potentialRead(of: player, current: player.grade, seasons: 1, observer: club.id,
                                                  quality: game.proScoutQuality(for: player.position, club: club.id))
                    let ceiling = game.hiddenCeiling(of: player).grade(at: player.position)
                    if (read.low...read.high).contains(Int(ceiling.rounded())) { ownInside += 1 }
                    ownMiss += abs(Double(read.low + read.high) / 2 - ceiling)
                    ownTotal += 1
                }
            }
        }
        let ownShare = Double(ownInside) / Double(ownTotal)
        XCTAssertGreaterThan(ownShare, 0.45)
        XCTAssertLessThan(ownShare, 0.9, "Even a club's own read must not reveal the ceiling")
        XCTAssertGreaterThan(ownMiss / Double(ownTotal), 1.5, "The read's midpoint must carry real error")
    }

    func testTheForecastUsesAvailableLearningAndExpectedGameWork() {
        let young = PotentialCareerPath(age: 22, position: .cb, workload: 0.5, teaching: 1, knowsCurrentGrade: true)
        let older = PotentialCareerPath(age: 26, position: .cb, workload: 0.5, teaching: 1, knowsCurrentGrade: true)
        let strongStaff = PotentialCareerPath(age: 22, position: .cb, workload: 0.5, teaching: 1.25, knowsCurrentGrade: true)
        let onField = young.peak(estimatedRoom: 20, gameWork: 0.85)
        let onBench = young.peak(estimatedRoom: 20, gameWork: 0.15)
        XCTAssertGreaterThan(onField, onBench + 3)
        XCTAssertLessThan(onField, 20)
        XCTAssertLessThan(older.peak(estimatedRoom: 20, gameWork: 0.85), onField)
        XCTAssertGreaterThan(strongStaff.peak(estimatedRoom: 20, gameWork: 0.85), onField)
        let range = young.range(current: 97, room: 3)
        XCTAssertGreaterThanOrEqual(range.low, 97)
        XCTAssertGreaterThanOrEqual(range.high, range.low)
        XCTAssertLessThanOrEqual(range.high, 99)
        let outside = PotentialCareerPath(age: 22, position: .cb, workload: 0.5, teaching: 1, knowsCurrentGrade: false)
        let ownRange = young.range(current: 70, room: 16)
        let outsideRange = outside.range(current: 70, room: 16)
        XCTAssertLessThanOrEqual(outsideRange.low, ownRange.low)
        XCTAssertGreaterThan(outsideRange.high, ownRange.high)
    }

    func testOwnPlayersStartFromTheirTrueOverallAndVeteransShowAtPeak() throws {
        let game = Career(seed: 11809)
        let club = game.clubs[4]
        let young = try XCTUnwrap(club.players.first { $0.age <= 24 })
        let own = game.potentialRead(of: young, observer: club.id)
        XCTAssertGreaterThanOrEqual(own.low, young.grade)
        let veteran = try XCTUnwrap(club.players.first { $0.age >= 31 && $0.position != .qb && $0.position != .k && $0.position != .p })
        XCTAssertEqual(game.potentialRead(of: veteran, observer: club.id).text, "At peak")
        // Two clubs can disagree about the same player.
        let others = game.clubs.flatMap(\.players).filter { $0.age <= 22 }
        XCTAssertTrue(others.contains { game.potentialRead(of: $0, observer: 1) != game.potentialRead(of: $0, observer: 2) })
    }

    func testRookiesEnterBelowThePrimeTheyCanGrowInto() throws {
        XCTAssertGreaterThan(PlayerCeiling.rookieHeadStart(age: 21, position: .qb, level: 70), PlayerCeiling.rookieHeadStart(age: 25, position: .qb, level: 70))
        XCTAssertGreaterThan(PlayerCeiling.rookieHeadStart(age: 25, position: .qb, level: 70), 0)
        XCTAssertEqual(PlayerCeiling.rookieHeadStart(age: 28, position: .cb, level: 70), 0)
        // A prospect already near the top of the scale has less growth left to realize.
        XCTAssertLessThan(PlayerCeiling.rookieHeadStart(age: 21, position: .wr, level: 90), PlayerCeiling.rookieHeadStart(age: 21, position: .wr, level: 70))
        let game = Career(seed: 11810)
        let board = try XCTUnwrap(game.draft?.board)
        XCTAssertTrue(board.allSatisfy { $0.athlete.ceiling != nil })
        // The typical prospect's ceiling sits above where he enters by more than his head start.
        let young = board.filter { $0.athlete.age <= 22 }
        let room = young.reduce(0.0) { $0 + $1.athlete.ceiling!.grade(at: $1.athlete.position) - $1.athlete.skills.grade(at: $1.athlete.position) }
        let headStart = young.reduce(0.0) {
            $0 + PlayerCeiling.rookieHeadStart(age: $1.athlete.age, position: $1.athlete.position, level: $1.athlete.skills.grade(at: $1.athlete.position))
        }
        XCTAssertGreaterThan(room, headStart)
        // Each prospect's scouted potential sits at or above the club's read of him today.
        for prospect in board.prefix(40) {
            let current = prospect.scoutingEstimate(observer: 0)
            XCTAssertGreaterThanOrEqual(game.potentialRead(of: prospect, observer: 0).low, (current.low + current.high) / 2)
        }
    }

    func testAnOffseasonRecordsTheMentorAndStoresEveryCeiling() throws {
        var season = Career(seed: 11811)
        let club = try XCTUnwrap(season.openings.first)
        try season.acceptJob(club)
        season.staffOffice?.secureJob = true
        for _ in 1...22 { try season.advanceWeek() }
        let pairings = season.mentoring(on: season.clubs[club])
        try season.openRetention()
        XCTAssertTrue(season.clubs.allSatisfy { $0.players.allSatisfy { $0.ceiling != nil } })
        XCTAssertTrue(season.market?.freeAgents.allSatisfy { $0.ceiling != nil } ?? false)
        let mentored = try XCTUnwrap(pairings.first { season.priorSeasons($0.key).last?.development?.mentor != nil })
        let review = try XCTUnwrap(season.priorSeasons(mentored.key).last?.development)
        XCTAssertEqual(review.mentor?.hasPrefix(mentored.value.mentor.name), true)
        let notes = review.evidence(for: try XCTUnwrap(season.priorSeasons(mentored.key).last), at: mentored.value.mentor.position, observer: review.club)
        XCTAssertTrue(notes.contains { $0.hasPrefix("Mentor · ") })
    }
}
