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

    func testPartialFilmPricesOnlyTheTrackedTargetsAndRoutes() throws {
        var game = Career(seed: 114)
        try game.acceptJob(game.openings[0])
        let receiver = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr })
        let club = try XCTUnwrap(game.userClub)
        var old = PlayerLine()
        old.targets = 100; old.catches = 65; old.receivingYards = 750
        var current = PlayerLine()
        current.targets = 20; current.catches = 14; current.receivingYards = 140
        game.market?.lastSeason[receiver.id] = old
        game.statistics[receiver.id] = current
        let raw = game.evaluation(of: receiver, for: club)
        var tape = FilmCounts()
        tape.firstReads = 20; tape.wonWindow = 10; tape.catchableTargets = 14
        current.film = tape
        game.statistics[receiver.id] = current
        let partial = game.evaluation(of: receiver, for: club)
        let context = (0.68 - 0.70) * 8 + (0.50 - 0.52) * 8
        XCTAssertEqual(partial.projectedGrade - raw.projectedGrade, context / 6, accuracy: 0.000_001)
        XCTAssertTrue(partial.evidence.contains("14 catchable on 20 charted targets"))
        XCTAssertEqual(game.receiverValuationRead(for: receiver, club: club, value: partial)?.opportunities,
                       "Catchable · 14/20 targets · 100 uncharted · Limited sample")

        var olderTape = FilmCounts()
        olderTape.firstReads = 100; olderTape.wonWindow = 50; olderTape.catchableTargets = 70
        game.market?.lastSeason[receiver.id]?.film = olderTape
        let full = game.evaluation(of: receiver, for: club)
        XCTAssertEqual(full.projectedGrade - raw.projectedGrade, context, accuracy: 0.000_001)
        XCTAssertTrue(full.evidence.contains("84 catchable targets"))

        game.market?.lastSeason[receiver.id]?.film = nil
        game.statistics[receiver.id] = PlayerLine()
        let oldBox = game.evaluation(of: receiver, for: club)
        var routes = FilmCounts()
        routes.firstReads = 36; routes.wonWindow = 27
        game.statistics[receiver.id]?.film = routes
        let routesOnly = game.evaluation(of: receiver, for: club)
        XCTAssertEqual(routesOnly.projectedGrade - oldBox.projectedGrade, (0.75 - 0.52) * 8 * 0.2, accuracy: 0.000_001)
        XCTAssertTrue(routesOnly.evidence.contains("Catchability uncharted"))
    }

    func testOldAndNewGamesKeepCountAcrossWeeklyTotalsAndReopening() throws {
        var old = PlayerLine()
        old.targets = 19; old.catches = 12
        var readsOnly = PlayerLine()
        var chart = FilmCounts()
        chart.firstReads = 5
        readsOnly.film = chart
        var game = PlayerLine()
        game.targets = 23; game.catches = 14
        chart.catchableTargets = 14
        game.film = chart

        var season = old
        season.add(readsOnly)
        XCTAssertEqual(season.matchedCatchability.targets, 0)
        season.add(game)
        XCTAssertEqual(season.matchedCatchability.targets, 23)
        XCTAssertEqual(season.targets, 42)
        let saved = try PropertyListEncoder().encode(season)
        let reopened = try PropertyListDecoder().decode(PlayerLine.self, from: saved)
        var career = game
        career.add(reopened)
        career.add(old)
        XCTAssertEqual(career.matchedCatchability.targets, 46)
        XCTAssertEqual(career.targets, 84)
        XCTAssertEqual(career.film?.catchableTargets, 28)
        var complete = game
        complete.add(game)
        XCTAssertNil(complete.partialCatchability)
        XCTAssertEqual(complete.matchedCatchability.targets, 46)
    }

    func testAlreadyBlendedLegacyLineRecoversOnlyMatchedOutcomes() throws {
        var mixed = PlayerLine()
        mixed.targets = 42; mixed.catches = 26
        var film = FilmCounts(), depth = ReceivingDepth()
        for index in 0..<23 { depth.record(airYards: 8, caught: index < 14) }
        film.receivingDepth = depth; film.firstReads = 29; film.catchableTargets = 14
        mixed.film = film
        XCTAssertEqual(mixed.matchedCatchability, CatchabilitySample(targets: 23, catchable: 14))

        // An older drop has no matching target bucket. Its existence is retained in the original film.
        mixed.film?.catchableTargets = 15; mixed.film?.drops = 1
        XCTAssertEqual(mixed.matchedCatchability, CatchabilitySample())
        var league = Career(seed: 114)
        let club = league.openings[0]
        try league.acceptJob(club)
        let receiver = try XCTUnwrap(league.clubs[club].depth(at: .wr).first)
        league.market?.lastSeason[receiver.id] = nil
        func read(_ line: PlayerLine) throws -> ReceiverValuationRead {
            league.statistics[receiver.id] = line
            return try XCTUnwrap(league.receiverValuationRead(for: receiver, club: club, value: league.evaluation(of: receiver, for: club)))
        }
        XCTAssertEqual(try read(mixed).opportunities, "Catchable · 15 recorded · Target coverage unknown")
        XCTAssertTrue(try read(mixed).execution.hasSuffix("1 recorded drop"))
        var game = PlayerLine()
        game.targets = 5; game.catches = 2
        game.film = FilmCounts()
        game.film?.catchableTargets = 3; game.film?.drops = 1
        mixed.add(game)
        XCTAssertEqual(mixed.film?.catchableTargets, 18)
        XCTAssertEqual(mixed.matchedCatchability, CatchabilitySample(targets: 5, catchable: 3, drops: 1))
        XCTAssertEqual(try read(mixed).opportunities, "Catchable · 3/5 targets · 42 uncharted · Limited sample")
        XCTAssertTrue(try read(mixed).execution.hasSuffix("1 drop"))
        let reopened = try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(mixed))
        XCTAssertEqual(reopened.matchedCatchability, mixed.matchedCatchability)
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
