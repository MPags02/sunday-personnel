import XCTest
@testable import PersonnelCore

final class MidseasonQuarterbackTests: XCTestCase {
    private func recordedCompetition(referenceYards: Int = 224, clubYards: Int = 96, evenRoom: Bool = false,
                                     reserveSkill: Double = 78) throws -> (Career, Int, Int, Int) {
        var game = Career(seed: 81132)
        try game.acceptJob(game.openings[0])
        let club = (game.userClub! + 1) % game.clubs.count
        let slots = game.clubs[club].players.indices.filter { game.clubs[club].players[$0].position == .qb }
        let first = slots[0], second = slots[1]
        for slot in slots {
            let skill: Double = evenRoom ? (slot == second ? reserveSkill : slot == first ? 70 : 55) : slot == second ? 95 : 45
            game.clubs[club].players[slot].skills = Skills(power: skill, speed: evenRoom ? 60 : slot == first ? 92 : 52,
                technique: skill, awareness: skill, hands: 60, stamina: 80)
        }
        let starter = game.clubs[club].players[first].id, reserve = game.clubs[club].players[second].id
        game.week = 9
        game.leagueGameStats = []
        game.teamStatistics = [:]
        for fixture in game.schedule where fixture.week <= 8 {
            var box = GameRecord(homeID: fixture.home, awayID: fixture.away)
            for id in [fixture.home,fixture.away] {
                let passer = game.clubs[id].depth(at: .qb)[0].id
                var line = PlayerLine()
                line.snaps = 50
                line.attempts = 32
                line.passYards = id == club ? clubYards : referenceYards
                box.players[passer] = line
                game.teamStatistics?[id, default: [:]][passer, default: PlayerLine()].add(line)
            }
            let home = Set(game.clubs[fixture.home].players.map(\.id))
            game.leagueGameStats?.append(try XCTUnwrap(LeagueGameStats(box, year: game.year, fixture: fixture, homeRoster: home)))
        }
        return (game,club,starter,reserve)
    }

    func testPoorLocalFilmAndMatchedPracticeCanPromoteAnIdleReserveOnlyForRivalClub() throws {
        let (snapshot,club,starter,reserve) = try recordedCompetition()
        let assignments = snapshot.clubs[club].players.filter { $0.position != .qb }.map(\.id)
        var staff = snapshot
        staff.reviewRivalQuarterbackRooms()
        XCTAssertEqual(staff.clubs[club].depth(at: .qb)[0].id, reserve)
        XCTAssertEqual(staff.clubs[club].players.filter { $0.position != .qb }.map(\.id), assignments)
        var human = snapshot
        human.userClub = club
        human.reviewRivalQuarterbackRooms()
        XCTAssertEqual(human.clubs[club].depth(at: .qb)[0].id, starter)
        var newStarter = snapshot
        newStarter.teamStatistics?[club]?[starter]?.attempts = 38
        newStarter.reviewRivalQuarterbackRooms()
        XCTAssertEqual(newStarter.clubs[club].depth(at: .qb)[0].id, starter)
        var healthyAlternative = snapshot
        let reserveSeat = try XCTUnwrap(healthyAlternative.clubs[club].players.firstIndex { $0.id == reserve })
        healthyAlternative.clubs[club].players[reserveSeat].weeksOut = 2
        healthyAlternative.reviewRivalQuarterbackRooms()
        XCTAssertEqual(healthyAlternative.clubs[club].depth(at: .qb)[0].id, starter)
    }

    func testProductiveDesignedKeepsCountInAdditionToPassingPracticeAndOlderSavesWaitForEvidence() throws {
        let (snapshot,club,starter,reserve) = try recordedCompetition()
        var runningClub = snapshot
        var usage = RushUsage()
        var keeps = RushProduction()
        keeps.carries = 22
        keeps.yards = 140
        keeps.firstDowns = 7
        usage.runs[.optionKeep] = keeps
        var line = try XCTUnwrap(runningClub.teamStatistics?[club]?[starter])
        line.rushUsage = usage
        line.rushes = 30
        runningClub.teamStatistics?[club]?[starter] = line
        XCTAssertEqual(line.missingKeeperYards(currentShare: 0.4, challengerShare: 0), 140.0 / Double(line.attempts + 30), accuracy: 0.001)
        XCTAssertEqual(line.missingKeeperYards(currentShare: 0.4, challengerShare: 0.2), 70.0 / Double(line.attempts + 30), accuracy: 0.001)
        XCTAssertEqual(line.missingKeeperYards(currentShare: 0.4, challengerShare: 0.6), 0)
        runningClub.reviewRivalQuarterbackRooms()
        XCTAssertEqual(runningClub.clubs[club].depth(at: .qb)[0].id, reserve)
        var older = snapshot
        older.leagueGameStats = nil
        older.reviewRivalQuarterbackRooms()
        XCTAssertEqual(older.clubs[club].depth(at: .qb)[0].id, starter)
    }

    func testEquallyDifficultOpponentsLeaveTheIncumbentInPlace() throws {
        let (snapshot,club,starter,_) = try recordedCompetition(referenceYards: 96)
        var league = snapshot
        league.reviewRivalQuarterbackRooms()
        XCTAssertEqual(league.clubs[club].depth(at: .qb)[0].id, starter)
    }

    func testTheStaffReviewsItsQuarterbackEachWeekFromWeekFiveThroughWeekSeventeen() throws {
        let (snapshot,club,starter,reserve) = try recordedCompetition()
        for (week, promoted) in [(9, true), (12, true), (17, true), (18, false)] {
            var staff = snapshot
            staff.week = week
            staff.reviewRivalQuarterbackRooms()
            XCTAssertEqual(staff.clubs[club].depth(at: .qb)[0].id, promoted ? reserve : starter, "Week \(week)")
        }
    }

    func testPoorFilmLowersThePracticeEdgeAReserveNeeds() throws {
        // A reserve who practices a little better: his practice edge over the incumbent is positive but well under
        // the full yard a reserve needs at the 0.6 film threshold. The projection's scale moves with the engine, so
        // choose his skill by that property.
        func practiceEdge(_ league: Career, club: Int, starter: Int, reserve: Int) -> Double? {
            let practice = league.passingEnvironment(for: club)
            guard let mine = practice.rosterProjection(for: starter), let his = practice.rosterProjection(for: reserve) else { return nil }
            return his.turnoverAdjustedPracticeYards - mine.turnoverAdjustedPracticeYards
        }
        var skill: Double?
        for candidate in stride(from: 70.5, through: 90, by: 0.5) where skill == nil {
            let (league, club, starter, reserve) = try recordedCompetition(evenRoom: true, reserveSkill: candidate)
            if let edge = practiceEdge(league, club: club, starter: starter, reserve: reserve), edge > 0.15, edge < 0.7 { skill = candidate }
        }
        let reserveSkill = try XCTUnwrap(skill)
        // Four yards per play behind other offenses: a reserve who practices a little better no longer needs a full yard.
        let (poor,club,_,reserve) = try recordedCompetition(evenRoom: true, reserveSkill: reserveSkill)
        var staff = poor
        staff.reviewRivalQuarterbackRooms()
        XCTAssertEqual(staff.clubs[club].depth(at: .qb)[0].id, reserve)
        // Just past the 0.6 threshold, the same small practice edge is not enough.
        let (mild,_,starter,_) = try recordedCompetition(clubYards: 200, evenRoom: true, reserveSkill: reserveSkill)
        staff = mild
        staff.reviewRivalQuarterbackRooms()
        XCTAssertEqual(staff.clubs[club].depth(at: .qb)[0].id, starter)
    }

    func testTheSeasonBeforeTheFirstAppointmentHasNoQuarterbackReviews() throws {
        let (snapshot,club,starter,_) = try recordedCompetition()
        var unappointed = snapshot
        unappointed.userClub = nil
        unappointed.reviewRivalQuarterbackRooms()
        XCTAssertEqual(unappointed.clubs[club].depth(at: .qb)[0].id, starter)
        XCTAssertNil(unappointed.rivalPracticeReads)
    }

    func testStaffReusesItsPracticeReadUntilTheOffenseOnTheFieldChanges() throws {
        let (snapshot,club,starter,reserve) = try recordedCompetition()
        var game = snapshot
        let first = game.practiceReads(for: game.clubs[club])
        XCTAssertNotNil(first[starter])
        XCTAssertNotNil(first[reserve])
        let lineup = try XCTUnwrap(game.rivalPracticeReads?[club]).lineup
        // The same healthy passers and starters reuse the stored read: an empty marker comes back unchanged.
        game.rivalPracticeReads?[club] = RivalPracticeRead(lineup: lineup, reads: [:])
        XCTAssertTrue(game.practiceReads(for: game.clubs[club]).isEmpty)
        // An injured passer changes who can take the field, so the staff practices again.
        let seat = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == reserve })
        game.clubs[club].players[seat].weeksOut = 2
        let rerun = game.practiceReads(for: game.clubs[club])
        XCTAssertNotNil(rerun[starter])
        XCTAssertNil(rerun[reserve])
        // So does a new season, and a changed offensive starter.
        game.clubs[club].players[seat].weeksOut = 0
        game.rivalPracticeReads?[club] = RivalPracticeRead(lineup: lineup, reads: [:])
        var nextYear = game
        nextYear.year += 1
        XCTAssertFalse(nextYear.practiceReads(for: nextYear.clubs[club]).isEmpty)
        var newReceiver = game
        let receivers = newReceiver.clubs[club].depth(at: .wr)
        newReceiver.clubs[club].move(receivers[2].id, to: 0)
        XCTAssertFalse(newReceiver.practiceReads(for: newReceiver.clubs[club]).isEmpty)
        // The read is saved with the career.
        let restored = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(restored.rivalPracticeReads, game.rivalPracticeReads)
    }
}
