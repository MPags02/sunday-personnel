import XCTest
@testable import PersonnelCore

final class DynastyTests: XCTestCase {
    func testPlayersHaveDistinctIdentitiesWithoutRerollingFootballAttributes() throws {
        for seed: UInt64 in [58, 730, 9018, 10927] {
            let game = Career(seed: seed)
            let veterans = game.clubs.flatMap(\.players) + (game.market?.freeAgents ?? [])
            XCTAssertEqual(Set(veterans.map(\.name)).count, veterans.count)
            let names = try XCTUnwrap(game.draft?.board.map { $0.athlete.name })
            XCTAssertEqual(Set(names).count, names.count)
        }
        var seed = RandomSource(seed: 43), sameSeed = seed
        var original = RosterFactory.athlete(id: 54, position: .wr, age: 22, level: 72, random: &seed)
        var used: Set<String> = [original.name]
        let namesake = RosterFactory.athlete(id: original.id, position: .wr, age: 22, level: 72, random: &sameSeed, usedNames: &used)
        XCTAssertEqual(used.count, 2)
        XCTAssertNotEqual(original.name, namesake.name)
        original.name = namesake.name
        XCTAssertEqual(original, namesake)
        XCTAssertEqual(seed.state, sameSeed.state)
    }

    func testGeneratedLeaguesProduceDifferentJobsAndPlayableSeasons() throws {
        var champions = Set<Int>()
        var playoffOfferQBAges = Set<Int>()
        var points = 0, fixtures = 0, attempts = 0, completed = 0, sacks = 0
        for seed in 20..<32 {
            var game = Career(seed: UInt64(seed))
            for id in game.openings where game.offices[id].mandate == "Reach the playoffs" {
                if let qb = game.clubs[id].depth(at: .qb).first { playoffOfferQBAges.insert(qb.age) }
            }
            try game.acceptJob(game.openings[seed % 3])
            for _ in 1...22 { try game.advanceWeek() }
            let regular = game.schedule.filter { $0.week <= 18 }
            XCTAssertEqual(regular.filter(\.played).count, 272)
            for fixture in regular {
                points += try XCTUnwrap(fixture.homeScore) + XCTUnwrap(fixture.awayScore)
                fixtures += 1
            }
            for line in game.statistics.values {
                attempts += line.attempts
                completed += line.completions
                sacks += line.sacksTaken
            }
            champions.insert(try XCTUnwrap(game.history.first?.champion))
        }
        let scoring = Double(points) / Double(fixtures * 2)
        let completionRate = Double(completed) / Double(attempts)
        let sackRate = Double(sacks) / Double(attempts + sacks)
        print("12 seeded leagues: \(fixtures) regular-season games, \(scoring) points/team, \(completionRate) completions/attempt, \(sackRate) sacks/(attempts+sacks)")
        XCTAssertTrue((15...33).contains(scoring))
        XCTAssertTrue((0.46...0.78).contains(completionRate))
        XCTAssertTrue((0.02...0.16).contains(sackRate))
        XCTAssertGreaterThan(champions.count, 2)
        XCTAssertGreaterThan(playoffOfferQBAges.count, 1)
    }

    func testThirtyYearCareerHasSolventClubsAndContinuousHistory() throws {
        var career = Career(seed: 6026)
        XCTAssertEqual(career.market?.cap, 255_000)
        let user = career.openings[1]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        var drafted = 0
        for season in 0..<30 {
            for _ in 1...22 { try career.advanceWeek() }
            XCTAssertEqual(career.history.count, season + 1)
            try career.openRetention()
            XCTAssertEqual(career.market?.cap, 255_000, "Cap changed entering offseason \(season + 1)")
            try career.openFreeAgency()
            try career.resolveMarketRound()
            try career.beginDraft()
            while career.market?.phase == .draft {
                let board = try XCTUnwrap(career.draft)
                let player = try XCTUnwrap(board.board.filter { $0.teamID == nil }.max {
                    $0.report(observer: user).high < $1.report(observer: user).high
                })
                try career.chooseProspect(player.id)
            }
            let collegeClass = try XCTUnwrap(career.draft?.board)
            // Compensatory picks (#275) join the regular 224 from the second draft on.
            let picks = try XCTUnwrap(career.draft?.order.count)
            XCTAssertEqual(picks, 224 + (career.draft?.compensatoryAwards?.count ?? 0))
            if season > 0 { XCTAssertEqual(picks, 256) }
            drafted += picks
            try career.completeCampRoster(for: user)
            try career.startNextSeason()
            let archive = try XCTUnwrap(career.draftArchive)
            let rookies = archive.values.filter { $0.collegeClassYear == career.year }
            // The camp class joins the board when the draft ends. Its rookies who went home at the deadline keep no file.
            let draftClass = collegeClass.filter { !CampClass.isMember($0.id) }
            let campClass = Set(collegeClass.filter { CampClass.isMember($0.id) }.map(\.id))
            XCTAssertFalse(campClass.isEmpty)
            XCTAssertEqual(Set(rookies.map(\.id)).subtracting(campClass), Set(draftClass.map(\.id)))
            XCTAssertTrue(Set(rookies.map(\.id)).isSubset(of: Set(collegeClass.map(\.id))))
            XCTAssertLessThan(rookies.filter { campClass.contains($0.id) }.count, campClass.count / 2)
            XCTAssertEqual(Set(rookies.compactMap(\.draftSlot)), Set(1...picks))
            XCTAssertEqual(Set(rookies.filter { $0.draftSlot == nil }.map(\.id)).subtracting(campClass),
                           Set(draftClass.filter { $0.teamID == nil }.map(\.id)))
            let market = try XCTUnwrap(career.market)
            XCTAssertEqual(market.cap, 255_000)
            for club in career.clubs {
                XCTAssertEqual(club.players.count, 53)
                XCTAssertGreaterThanOrEqual(market.capRoom(for: club), 0)
                XCTAssertTrue(club.players.allSatisfy { market.contracts[$0.id]?.years ?? 0 > 0 })
            }
            let ids = career.clubs.flatMap(\.players).map(\.id)
            XCTAssertEqual(Set(ids).count, 32 * 53)
            XCTAssertTrue(Set(ids).isDisjoint(with: market.freeAgents.map(\.id)))
            XCTAssertEqual(career.schedule.count, 272)
            XCTAssertEqual(career.year, 2027 + season)
        }
        XCTAssertGreaterThan(Set(career.history.map(\.champion)).count, 3)
        XCTAssertEqual(career.draftArchive?.values.filter { $0.draftSlot != nil }.count, drafted)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(career)
        let saved = try Data(contentsOf: folder.appendingPathComponent(career.id.uuidString).appendingPathExtension("career"))
        let opened = Date()
        let restored = try disk.load(career.id)
        let seconds = Date().timeIntervalSince(opened)
        XCTAssertEqual(restored, career)
        let games = try XCTUnwrap(restored.filmArchive)
        XCTAssertNil(restored.leagueGameStats)
        XCTAssertEqual(restored.leagueGameSeasons?.count, 30)
        XCTAssertEqual(restored.leagueGameSeasons?.values.reduce(0) { $0 + $1.count }, 272 * 30)
        let passer = try XCTUnwrap(restored.leagueLeaders(in: 2026, for: .passing).first)
        let starts = restored.leaderGames(for: passer.id, season: 2026, stat: .passing)
        XCTAssertEqual(starts.reduce(0) { $0 + $1.value }, passer.total)
        XCTAssertNil(restored.leaderGameCoverage(for: passer, season: 2026, games: starts))
        XCTAssertTrue(games.allSatisfy { $0.gameBook != nil })
        for game in [try XCTUnwrap(games.first), try XCTUnwrap(games.last)] {
            let book = try XCTUnwrap(game.gameBook?.read())
            let points = try XCTUnwrap(book.totals.first { $0.label == BoxStat.points.rawValue })
            XCTAssertEqual(points.away, game.awayPoints)
            XCTAssertEqual(points.home, game.homePoints)
        }
        print("30-season save: \(saved.count / 1_048_576) MiB, \(games.count) archived games, opened in \(seconds) s")
        print("30-season dynasty: \(Set(career.history.map(\.champion)).count) different champions")
    }
}
