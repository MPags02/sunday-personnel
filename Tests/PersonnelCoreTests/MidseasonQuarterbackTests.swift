import XCTest
@testable import PersonnelCore

final class MidseasonQuarterbackTests: XCTestCase {
    private func recordedCompetition(referenceYards: Int = 224, clubYards: Int = 96, evenRoom: Bool = false) throws -> (Career, Int, Int, Int) {
        var game = Career(seed: 81132)
        try game.acceptJob(game.openings[0])
        let club = (game.userClub! + 1) % game.clubs.count
        let slots = game.clubs[club].players.indices.filter { game.clubs[club].players[$0].position == .qb }
        let first = slots[0], second = slots[1]
        for slot in slots {
            let skill: Double = evenRoom ? (slot == second ? 78 : slot == first ? 70 : 55) : slot == second ? 95 : 45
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
        // Four yards per play behind other offenses: a reserve who practices a little better no longer needs a full yard.
        let (poor,club,_,reserve) = try recordedCompetition(evenRoom: true)
        var staff = poor
        staff.reviewRivalQuarterbackRooms()
        XCTAssertEqual(staff.clubs[club].depth(at: .qb)[0].id, reserve)
        // Just past the 0.6 threshold, the same small practice edge is not enough.
        let (mild,_,starter,_) = try recordedCompetition(clubYards: 200, evenRoom: true)
        staff = mild
        staff.reviewRivalQuarterbackRooms()
        XCTAssertEqual(staff.clubs[club].depth(at: .qb)[0].id, starter)
    }
}
