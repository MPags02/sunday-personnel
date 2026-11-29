import XCTest
@testable import PersonnelCore

final class ReceiverValuationTests: XCTestCase {
    func testContractFilmDatesFollowTheGamesAcrossClubsAndOffseasons() throws {
        var game = Career(seed: 27_510, year: 2027)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = game.clubs[club].depth(at: .rb)[0], otherClub = (club + 1) % game.clubs.count
        var earlier = PlayerLine(), firstClub = PlayerLine(), secondClub = PlayerLine()
        earlier.snaps = 586
        earlier.rushes = 265
        earlier.rushYards = 1256
        firstClub.snaps = 39
        firstClub.rushes = 19
        firstClub.rushYards = 73
        secondClub.snaps = 31
        secondClub.rushes = 13
        secondClub.rushYards = 59
        game.statistics[player.id] = PlayerLine()
        XCTAssertNil(game.contractFilmPeriod(player.id))
        game.market?.lastSeason[player.id] = earlier
        XCTAssertEqual(game.contractFilmPeriod(player.id), "2026 regular season · All clubs")
        game.teamStatistics = [club: [player.id: firstClub], otherClub: [player.id: secondClub]]
        game.statistics[player.id] = firstClub
        game.statistics[player.id]?.add(secondClub)
        for buyer in [club, otherClub] {
            let evidence = game.evaluation(of: player, for: buyer).evidence
            XCTAssertTrue(evidence.hasPrefix("2026–2027 regular seasons · All clubs · 1388 yards on 297 carries."))
        }
        game.market?.lastSeason[player.id] = nil
        XCTAssertTrue(game.evaluation(of: player, for: club).evidence.hasPrefix("2027 regular season · All clubs · 132 yards on 32 carries."))
        game.market?.phase = .camp
        game.market?.lastSeason[player.id] = game.statistics.removeValue(forKey: player.id)
        XCTAssertEqual(game.contractFilmPeriod(player.id), "2027 regular season · All clubs")
    }

    func testRecentFilmIncludesBothReadsAndShowsTheBuyingClub() throws {
        var game = Career(seed: 64)
        try game.acceptJob(game.openings[0])
        let receiver = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr })
        let club = try XCTUnwrap(game.userClub)
        var prior = PlayerLine()
        prior.targets = 4
        prior.catches = 2
        prior.receivingYards = 30
        var film = FilmCounts()
        film.firstReads = 4
        film.wonWindow = 2
        film.catchableTargets = 3
        film.drops = 1
        prior.film = film
        var current = PlayerLine()
        current.targets = 4
        current.catches = 3
        current.receivingYards = 23
        current.film = FilmCounts()
        current.film?.catchableTargets = 3
        var second = SecondRouteWork()
        second.reads = 7
        second.openings = 5
        current.film?.assignments = ProAssignments()
        current.film?.assignments?.secondRoutes = second
        game.market?.lastSeason[receiver.id] = prior
        game.statistics[receiver.id] = current

        for buyer in [club, (club + 1) % game.clubs.count] {
            let value = game.evaluation(of: receiver, for: buyer)
            let report = try XCTUnwrap(game.receiverValuationRead(for: receiver, club: buyer, value: value))
            XCTAssertEqual(report.production, "2025–2026 regular seasons · All clubs · 5 catches · 53 yd")
            XCTAssertEqual(report.opportunities, "Catchable · 6/8 targets · Limited sample")
            XCTAssertEqual(report.execution, "Open · 7/11 charted reads · 1 drop")
            XCTAssertTrue(report.job.contains(game.clubs[buyer].name))
            XCTAssertTrue(report.job.contains(value.job))
            XCTAssertTrue(report.job.contains(try XCTUnwrap(value.receiving?.quarterbacks)))
        }
        let passer = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        XCTAssertNil(game.receiverValuationRead(for: passer, club: club, value: game.evaluation(of: passer, for: club)))
    }

    func testUntargetedAndUntrackedFilmDoNotGradeHandsOrInventMisses() throws {
        var game = Career(seed: 114)
        try game.acceptJob(game.openings[0])
        let receiver = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .te })
        let club = try XCTUnwrap(game.userClub)
        var newer = PlayerLine()
        var tape = FilmCounts()
        tape.firstReads = 1
        newer.film = tape
        game.statistics[receiver.id] = newer
        func read(_ career: Career) throws -> ReceiverValuationRead {
            let value = career.evaluation(of: receiver, for: club)
            return try XCTUnwrap(career.receiverValuationRead(for: receiver, club: club, value: value))
        }
        XCTAssertEqual(try read(game).opportunities, "Targets · None in recent film")
        XCTAssertEqual(try read(game).execution, "Open · 0/1 charted reads · Hands untested")

        var untracked = PlayerLine()
        untracked.targets = 20
        untracked.catches = 11
        game.market?.lastSeason[receiver.id] = untracked
        XCTAssertEqual(try read(game).opportunities, "Targets · 20 · Catchability uncharted")
        newer.targets = 45
        newer.catches = 35
        newer.film?.catchableTargets = 35
        game.statistics[receiver.id] = newer
        XCTAssertEqual(try read(game).opportunities, "Catchable · 35/45 targets · 20 uncharted")
        XCTAssertEqual(try read(game).production, "2025–2026 regular seasons · All clubs · 46 catches · 0 yd")
    }
}
