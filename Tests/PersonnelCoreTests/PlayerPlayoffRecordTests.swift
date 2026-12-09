import XCTest
@testable import PersonnelCore

final class PlayerPlayoffRecordTests: XCTestCase {
    private func file(_ career: inout Career, home: Int, away: Int, week: Int, fixture: Int, seed: UInt64) throws -> GameRecord {
        career.week = week
        var match = try FootballGame(home: career.clubs[home], away: career.clubs[away], seed: seed, playoff: true)
        let game = match.finish()
        let final = Fixture(id: fixture, week: week, home: home, away: away,
                            homeScore: game.homePoints, awayScore: game.awayPoints)
        career.schedule.append(final)
        career.fileGame(game, fixture: final)
        return game
    }

    func testChampionshipHeadersMatchTheRoundListAcrossIncompleteAndDuplicateArchives() throws {
        var career = Career(seed: 64512)
        let year = career.year
        func film(year: Int, week: Int = 22, fixture: Int, points: Int) -> FilmEntry {
            FilmEntry(year: year, week: week, fixture: fixture, home: 0, away: 1,
                      homePoints: points, awayPoints: 10, plays: [])
        }
        var result = GameRecord(homeID: 0, awayID: 1)
        result.homePoints = 24
        result.awayPoints = 21
        let book = try XCTUnwrap(ArchivedGameBook(GameBook(game: result, clubs: career.clubs)))
        let final = Fixture(id: 284, week: 22, home: 0, away: 1, homeScore: 24, awayScore: 21)
        career.filmArchive = [
            film(year: year, fixture: 284, points: 17),
            film(year: year, fixture: 284, points: 99),
            film(year: year + 2, week: 21, fixture: 284, points: 31),
            film(year: year + 3, fixture: 282, points: 14),
        ]
        career.otherPlayoffBooks = (year...year + 3).map {
            PlayoffGameBook(year: $0, fixture: final, game: result, participants: [], book: book)
        }

        let selected = career.recordedChampionships()
        XCTAssertEqual(Set(selected.keys), [year, year + 1, year + 3])
        XCTAssertEqual(selected[year]?.result.homePoints, 17)
        XCTAssertEqual(selected[year + 1]?.result.homePoints, 24)
        XCTAssertEqual(selected[year + 3]?.result.fixture, 284)
        for season in year...year + 4 {
            let previous = career.recordedPlayoffGames(in: season).first { $0.result.week == 22 }
            XCTAssertEqual(selected[season]?.id, previous?.id)
            XCTAssertEqual(selected[season]?.result.homePoints, previous?.result.homePoints)
            XCTAssertEqual(selected[season]?.result.awayPoints, previous?.result.awayPoints)
        }
    }

    func testClubAndRivalAppearancesComeFromTheActualBooksAndSurviveReopening() throws {
        var career = Career(seed: 64512)
        career.userClub = 0
        let first = try file(&career, home: 0, away: 1, week: 19, fixture: 272, seed: 901)
        let second = try file(&career, home: 2, away: 1, week: 20, fixture: 278, seed: 902)
        let last = try file(&career, home: 1, away: 3, week: 22, fixture: 284, seed: 903)
        let runner = try XCTUnwrap(career.clubs[1].depth(at: .rb).first)
        let rival = try XCTUnwrap(career.clubs[2].depth(at: .qb).first)
        var expected = PlayerLine()
        for game in [first, second, last] { expected.add(try XCTUnwrap(game.players[runner.id])) }
        XCTAssertGreaterThan(expected.rushes, 0)
        XCTAssertEqual(career.otherPlayoffBooks?.count, 1)
        XCTAssertEqual(career.filmArchive?.count, 2)
        XCTAssertTrue(career.leaderGames(for: runner.id, season: career.year, stat: .rushing).isEmpty)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(career)
        let reopened = try disk.load(career.id)
        let opponent = try XCTUnwrap(reopened.opposingPlayoffBook(year: career.year, fixture: 278))
        XCTAssertEqual([opponent.week, opponent.away, opponent.home], [20, 1, 2])
        XCTAssertEqual([opponent.awayPoints, opponent.homePoints], [second.awayPoints, second.homePoints])
        let box = try XCTUnwrap(opponent.book.read())
        XCTAssertEqual(box, GameBook(game: second, clubs: career.clubs))

        struct LegacyArchive: Codable { let data: Data }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let raw = try encoder.encode(box)
        let legacy = try encoder.encode(LegacyArchive(data: raw))
        let packed = try PropertyListDecoder().decode(ArchivedGameBook.self, from: legacy)
        XCTAssertEqual(packed.read(), box)
        let saved = try PropertyListDecoder().decode(LegacyArchive.self, from: encoder.encode(packed))
        XCTAssertEqual(saved.data, raw)
        XCTAssertNil(reopened.opposingPlayoffBook(year: career.year - 1, fixture: 278))
        XCTAssertNil(reopened.opposingPlayoffBook(year: career.year, fixture: 272))
        let rounds = reopened.recordedPlayoffGames(in: career.year)
        XCTAssertEqual(rounds.map { $0.result.week }, [22,20,19])
        if case .box(let saved) = rounds[1] {
            XCTAssertEqual(saved.fixture, 278)
        } else { XCTFail("The other club's divisional game has a stored box.") }
        var checks = 0
        XCTAssertThrowsError(try reopened.playoffRecord(for: runner.id, season: career.year, checkingCancellation: {
            checks += 1
            if checks == 3 { throw CancellationError() }
        })) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(checks, 3)
        let record = reopened.playoffRecord(for: runner.id, season: career.year)
        XCTAssertEqual(record.total, expected)
        XCTAssertEqual(record.games.map(\.week), [22, 20, 19])
        XCTAssertEqual(record.games.map(\.club), [1, 1, 1])
        XCTAssertEqual(record.games.map(\.player.name), Array(repeating: runner.name, count: 3))
        XCTAssertEqual(record.booksOnFile, 3)
        XCTAssertEqual(record.leagueGamesPlayed, 3)
        XCTAssertNil(record.coverage)
        XCTAssertEqual(reopened.playoffRecord(for: rival.id).games.first?.player.line, second.players[rival.id])
        XCTAssertTrue(reopened.playoffRecord(for: -1).games.isEmpty)
        XCTAssertEqual(reopened.playoffRecord(for: -1).appearanceCount, "0 appearances")
        XCTAssertTrue(reopened.statistics.isEmpty)
        XCTAssertTrue(reopened.priorSeasons(runner.id).isEmpty)
    }

    func testCareerPlayoffRecordDerivesEachSeasonAndItsCoverageAfterReopening() throws {
        var career = Career(seed: 64512)
        career.userClub = 0
        let priorYear = career.year
        let runner = try XCTUnwrap(career.clubs[1].depth(at: .rb).first)
        _ = try file(&career, home: 0, away: 1, week: 19, fixture: 272, seed: 901)
        _ = try file(&career, home: 2, away: 3, week: 20, fixture: 278, seed: 902)
        career.history.append(SeasonFinish(year: priorYear, champion: 0, runnerUp: 1, standings: []))
        career.year += 1
        career.schedule.removeAll { $0.week > 18 }
        _ = try file(&career, home: 0, away: 1, week: 19, fixture: 272, seed: 903)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(career)
        let reopened = try disk.load(career.id)

        let record = reopened.playoffRecord(for: runner.id)
        XCTAssertEqual(record.games.map(\.year), [career.year, priorYear])
        XCTAssertEqual(record.booksOnFile, 3)
        XCTAssertEqual(record.leagueGamesPlayed, 14)
        XCTAssertEqual(record.duringSeason(priorYear).coverage, "Partial league records · 2 of 13 playoff games on file")
        XCTAssertNil(record.duringSeason(career.year).coverage)

        for year in [priorYear, career.year, career.year + 1] {
            let filtered = record.duringSeason(year)
            let direct = reopened.playoffRecord(for: runner.id, season: year)
            XCTAssertEqual(filtered.games.map(\.id), direct.games.map(\.id))
            XCTAssertEqual(filtered.games.map(\.player.line), direct.games.map(\.player.line))
            XCTAssertEqual(filtered.total, direct.total)
            XCTAssertEqual(filtered.booksOnFile, direct.booksOnFile)
            XCTAssertEqual(filtered.leagueGamesPlayed, direct.leagueGamesPlayed)
            XCTAssertEqual(filtered.coverage, direct.coverage)
        }
    }

    func testKickedTryAloneAppearsInTheCorrectPlayoffBookAfterAPickSix() throws {
        var career = Career(seed: 64511)
        career.userClub = 2 // This rival wild-card game is filed outside the GM's highlights.
        career.week = 19
        let home = try AvailableRoster(career.clubs[0]), away = try AvailableRoster(career.clubs[1])
        let kicker = away.specialist(.k)
        let kicking = away.specialTeams(.kickProtection, specialist: kicker).map(\.id)
        let rushing = home.specialTeams(.kickRush).map(\.id)
        let qb = home.specialist(.qb).id
        let defender = try XCTUnwrap(away.byPosition[.cb]?.first?.id)
        var pick = PlayEvent(id: 0, quarter: 4, seconds: 37, offenseID: 0, down: 3, toGo: 5,
                             spot: 40, kind: .interception, yards: 0)
        pick.offensiveUnit = [qb]
        pick.defensiveUnit = [defender]
        pick.passerID = qb
        pick.returnerID = defender
        pick.defenderID = defender
        pick.scoringTeam = 1
        pick.points = 7
        pick.extraPointKickerID = kicker.id
        pick.extraPointPersonnel = ExtraPointPersonnel(kicking: kicking, rushing: rushing)
        var game = GameRecord(homeID: 0, awayID: 1)
        game.append(pick)
        XCTAssertEqual(Set(game.participants(for: 0)), Set(rushing + [qb]))
        XCTAssertEqual(Set(game.participants(for: 1)), Set(kicking + [defender]))
        let fixture = Fixture(id: 272, week: 19, home: 0, away: 1, homeScore: 0, awayScore: 7)
        career.schedule.append(fixture)
        career.fileGame(game, fixture: fixture)
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        for (club, participant) in [(1, kicking[1]), (0, rushing[0])] {
            let record = reopened.playoffRecord(for: participant)
            XCTAssertEqual(record.games.map(\.club), [club])
            XCTAssertEqual(record.total.specialSnaps, 1)
            XCTAssertEqual(record.total.snaps, 1)
        }
        pick.extraPointPersonnel = nil
        var older = GameRecord(homeID: 0, awayID: 1)
        older.append(pick)
        XCTAssertEqual(Set(older.participants(for: 0)), [qb])
        XCTAssertEqual(Set(older.participants(for: 1)), [defender, kicker.id])
    }

    func testRushBreakdownIdentifiesWhichTypeScored() {
        var usage = RushUsage(), keep = RushProduction(), scramble = RushProduction()
        keep.carries = 1
        keep.yards = 1
        keep.firstDowns = 1
        keep.touchdowns = 1
        scramble.carries = 1
        scramble.yards = 7
        usage.runs = [.sneak: keep, .scramble: scramble]
        var line = PlayerLine()
        line.rushes = 2
        line.rushYards = 8
        line.rushTD = 1
        line.rushUsage = usage
        let facts = line.supportingFacts(at: .qb)
        XCTAssertTrue(facts.contains { $0.hasPrefix("QB sneaks · 1 for 1 yd · 1 TD") })
        XCTAssertTrue(facts.contains("Scrambles · 1 for 7 yd"))
    }

    func testLegacyFeaturedBooksRemainPartialAlongsideLaterSeasonsAndClubChanges() throws {
        var career = Career(seed: 8888)
        career.userClub = 0
        let oldYear = career.year
        let first = try file(&career, home: 0, away: 1, week: 19, fixture: 272, seed: 801)
        _ = try file(&career, home: 2, away: 3, week: 19, fixture: 273, seed: 802)
        let qb = try XCTUnwrap(career.clubs[1].depth(at: .qb).first)
        let rival = try XCTUnwrap(career.clubs[2].depth(at: .qb).first)
        career.filmArchive?[0].playoffParticipants = nil
        career.otherPlayoffBooks = nil
        let legacy = career.playoffRecord(for: qb.id)
        XCTAssertEqual(legacy.appearanceCount, "1 appearance on file")
        XCTAssertEqual(legacy.coverage, "Partial league records · 1 of 2 playoff games on file")
        XCTAssertEqual(legacy.total.attempts, first.players[qb.id]?.attempts)
        XCTAssertTrue(career.playoffRecord(for: rival.id).games.isEmpty)
        XCTAssertNotNil(career.playoffRecord(for: rival.id).coverage)
        career.history = [SeasonFinish(year: oldYear, champion: 0, runnerUp: 1, standings: [])]
        career.year += 1
        career.schedule = []
        career.clubs[1].players.removeAll { $0.id == qb.id }
        career.clubs[4].players.insert(qb, at: 0)
        career.clubs[4].move(qb.id, to: 0)
        let later = try file(&career, home: 4, away: 5, week: 19, fixture: 272, seed: 803)
        career.clubs[4].players.removeAll { $0.id == qb.id }
        career.retirees = [RetiredPlayer(athlete: qb, clubID: 4, year: career.year)]
        let careerLine = career.playoffRecord(for: qb.id)
        let earlier = try XCTUnwrap(career.recordedPlayoffGames(in: oldYear).first)
        let newer = try XCTUnwrap(career.recordedPlayoffGames(in: career.year).first)
        XCTAssertEqual(career.recordedPlayoffGames(in: oldYear).count, 1)
        XCTAssertEqual([earlier.result.fixture, newer.result.fixture], [272,272])
        XCTAssertEqual([earlier.result.home, newer.result.home], [0,4])
        XCTAssertEqual([earlier.result.homePoints, newer.result.homePoints], [first.homePoints, later.homePoints])
        XCTAssertNotEqual(earlier.id, newer.id)
        XCTAssertTrue(career.recordedPlayoffGames(in: oldYear - 1).isEmpty)
        XCTAssertEqual(careerLine.booksOnFile, 2)
        XCTAssertEqual(careerLine.leagueGamesPlayed, 14)
        XCTAssertEqual(careerLine.games.map(\.club), [4, 1])
        XCTAssertEqual(careerLine.total.attempts, (first.players[qb.id]?.attempts ?? 0) + (later.players[qb.id]?.attempts ?? 0))
        XCTAssertNil(career.playoffRecord(for: qb.id, season: career.year).coverage)
        XCTAssertEqual(career.playoffRecord(for: qb.id, season: oldYear).booksOnFile, 1)
    }
}
