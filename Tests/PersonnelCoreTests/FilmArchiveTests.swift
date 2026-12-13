import XCTest
@testable import PersonnelCore

final class FilmArchiveTests: XCTestCase {
    func testFinalChanceRetainsARealFourthDownStopOnceAndSurvivesReload() throws {
        var career = Career(seed: 211)
        try career.acceptJob(career.openings[0])
        let user = try XCTUnwrap(career.userClub)
        let fixture = try XCTUnwrap(career.schedule.first { $0.includes(user) })
        var game = GameRecord(homeID: fixture.home, awayID: fixture.away)
        game.homePoints = 17
        game.awayPoints = 21
        let stop = PlayEvent(id: 135, quarter: 4, seconds: 54, offenseID: fixture.home, down: 4, toGo: 3,
                             spot: 97, kind: .incompletion, yards: 0)
        let run = PlayEvent(id: 136, quarter: 4, seconds: 49, offenseID: fixture.away, down: 1, toGo: 10,
                            spot: 3, kind: .run, yards: 29)
        game.events = [stop, run]
        career.fileGame(game, fixture: fixture)
        let entry = try XCTUnwrap(career.archivedGame(for: fixture))
        let encoder = PropertyListEncoder(), decoder = PropertyListDecoder()
        let reopened = try decoder.decode(FilmEntry.self, from: encoder.encode(entry))
        XCTAssertEqual(reopened.keyPlays.first, stop)
        XCTAssertEqual(reopened.keyPlays.filter { $0.id == stop.id }.count, 1)
        XCTAssertTrue(reopened.keyPlays.contains(run))
        let playback = reopened.loadPlayback()
        XCTAssertEqual(playback.clips, reopened.plays)
        XCTAssertEqual(playback.keyPlays, reopened.keyPlays)
        XCTAssertEqual(playback.keyPlays.first, stop)
        var old = entry
        old.finalChancePlayID = nil
        let legacy = try decoder.decode(FilmEntry.self, from: encoder.encode(old))
        XCTAssertEqual(legacy.plays, legacy.keyPlays)

        old.plays.removeAll { $0.id == stop.id }
        career.filmArchive = [old]
        game.final = true
        game.playedFixture = .preseason(year: career.year, number: 1)
        career.latestGame = game
        career.restoreLatestFinalChance()
        XCTAssertEqual(career.filmArchive, [old])
        game.playedFixture = .scheduled(year: career.year - 1, week: fixture.week, fixture: fixture.id)
        career.latestGame = game
        career.restoreLatestFinalChance()
        XCTAssertEqual(career.filmArchive, [old])
        game.playedFixture = .scheduled(year: career.year, week: fixture.week, fixture: fixture.id)
        career.latestGame = game
        career.restoreLatestFinalChance()
        career.restoreLatestFinalChance()
        XCTAssertEqual(career.filmArchive, [entry])

        game.events[0].kind = .interception
        career.fileGame(game, fixture: fixture)
        let pick = try XCTUnwrap(career.archivedGame(for: fixture))
        XCTAssertEqual(pick.keyPlays.filter { $0.id == stop.id }.count, 1)
    }

    func testClubFilmLookupKeepsTheLatestRequestedHeaderAndItsFiledPlays() throws {
        var career = Career(seed: 5931)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        let fixtures = career.regularSeason(of: club)
        let first = fixtures[0]
        let second = fixtures[1]
        let missing = fixtures[2]
        let play = PlayEvent(id: 1, quarter: 1, seconds: 120, offenseID: first.home, down: 1, toGo: 10,
                             spot: 25, kind: .run, yards: 24)
        var game = GameRecord(homeID: first.home, awayID: first.away)
        game.events = [play]
        game.homePoints = 10
        career.fileGame(game, fixture: first)
        game.homePoints = 17
        career.fileGame(game, fixture: first)
        let newest = try XCTUnwrap(career.archivedGame(for: first))
        let filed = try FilmEntry.Filed(newest).reopen()
        let latestIndex = try XCTUnwrap(career.filmArchive?.indices.last)
        career.filmArchive?[latestIndex] = filed

        let otherGame = GameRecord(homeID: second.home, awayID: second.away)
        career.fileGame(otherGame, fixture: second)
        career.year -= 1
        game.homePoints = 24
        career.fileGame(game, fixture: first)
        career.year += 1

        let selected = career.archivedGames(for: [first, second, first, missing])
        XCTAssertEqual(Set(selected.keys), [first.id, second.id])
        XCTAssertEqual(selected[first.id], career.archivedGame(for: first))
        XCTAssertEqual(selected[second.id], career.archivedGame(for: second))
        XCTAssertEqual(selected[first.id]?.homePoints, 17)
        XCTAssertTrue(try XCTUnwrap(selected[first.id]).hasFiledPlays)
        XCTAssertEqual(selected[first.id]?.keyPlays, [play])
        XCTAssertTrue(career.archivedGames(for: []).isEmpty)
    }

    func testFinalChanceRequiresALiveOneScoreOpportunityAndTheLastLosingPossession() {
        var game = GameRecord(homeID: 0, awayID: 1)
        game.homePoints = 21
        game.awayPoints = 27
        let sack = PlayEvent(id: 155, quarter: 4, seconds: 7, offenseID: 0, down: 1, toGo: 10,
                             spot: 53, kind: .sack, yards: -4)
        game.events = [sack]
        XCTAssertEqual(game.finalChance, sack)
        game.events[0].seconds = 140
        XCTAssertNil(game.finalChance)
        game.events[0].quarter = 5
        XCTAssertEqual(game.finalChance?.id, sack.id)
        game.events[0].kind = .missedKick
        XCTAssertNil(game.finalChance)
        game.homePoints = 24
        XCTAssertEqual(game.finalChance?.kind, .missedKick)
        var later = sack
        later.offenseID = 1
        later.kind = .fieldGoal
        later.points = 3
        game.events.append(later)
        XCTAssertNil(game.finalChance)
        game.events[1].points = 0
        game.events[1].kind = .kneel
        XCTAssertEqual(game.finalChance?.kind, .missedKick)
        game.homePoints = 27
        XCTAssertNil(game.finalChance)
        game.homePoints = 17
        XCTAssertNil(game.finalChance)
        game.homePoints = 24
        for excluded in [PlayKind.kickoff, .punt, .kneel, .offensivePenalty] {
            game.events[0].kind = excluded
            XCTAssertNil(game.finalChance)
        }
    }

    func testGameBookPreservesBothTeamsAndEveryParticipantAfterAnotherWeek() throws {
        var career = Career(seed: 5931)
        try career.acceptJob(career.openings[0])
        try career.advanceWeek()
        let played = try XCTUnwrap(career.latestGame)
        let entry = try XCTUnwrap(career.filmArchive?.first)
        let book = try XCTUnwrap(entry.gameBook?.read())
        for (id, players) in [(played.awayID, book.away), (played.homeID, book.home)] {
            XCTAssertEqual(Set(players.map(\.id)), Set(played.participants(for: id)))
            for p in players {
                let athlete = try XCTUnwrap(career.clubs[id].players.first { $0.id == p.id })
                XCTAssertEqual(p.name, athlete.name)
                XCTAssertEqual(p.age, athlete.age)
                XCTAssertEqual(p.line, played.players[p.id])
            }
        }
        let points = try XCTUnwrap(book.totals.first { $0.label == BoxStat.points.rawValue })
        XCTAssertEqual(points.away, played.awayPoints)
        XCTAssertEqual(points.home, played.homePoints)
        try career.advanceWeek()
        let encoder = PropertyListEncoder()
        let saved = try encoder.encode(try XCTUnwrap(career.filmArchive?.first))
        let restored = try PropertyListDecoder().decode(FilmEntry.self, from: saved)
        XCTAssertEqual(restored.gameBook?.read(), book)
        var legacy = restored
        legacy.gameBook = nil
        let old = try PropertyListDecoder().decode(FilmEntry.self, from: encoder.encode(legacy))
        XCTAssertNil(old.gameBook)
        XCTAssertEqual(old.plays, entry.plays)
    }

    func testArchiveSeparatesKickDistanceFromGainsAndPreservesMatchupEvidence() throws {
        var career = Career(seed: 211)
        try career.acceptJob(career.openings[0])
        let user = try XCTUnwrap(career.userClub)
        let fixture = try XCTUnwrap(career.schedule.first { $0.includes(user) })
        let tackle = try XCTUnwrap(career.clubs[fixture.home].depth(at: .ot).first)
        let rusher = try XCTUnwrap(career.clubs[fixture.away].depth(at: .edge).first)
        var game = GameRecord(homeID: fixture.home, awayID: fixture.away)
        func event(_ id: Int, _ kind: PlayKind, _ yards: Int) -> PlayEvent {
            PlayEvent(id: id, quarter: 4, seconds: 100 - id, offenseID: fixture.home, down: 3, toGo: 8, spot: 24, kind: kind, yards: yards)
        }
        for i in 0..<3 {
            var play = event(i, .sack, -6)
            play.blockerID = tackle.id
            play.rusherID = rusher.id
            play.pass = PassEvidence(lookedDeep: true, target: nil, routeTime: 3.5, pressureTime: 2.1, actionTime: 2.2,
                                     separated: false, pressured: true, result: .sacked, yards: -6)
            game.events.append(play)
        }
        game.events.append(event(3, .completion, 23))
        game.events.append(event(4, .interception, 0))
        game.events.append(event(5, .punt, 61))
        career.fileGame(game, fixture: fixture)
        let file = try XCTUnwrap(career.archivedGame(for: fixture))
        XCTAssertEqual(file.plays.map(\.id), [2, 3, 4])
        XCTAssertEqual(file.reviewPlayID, 2)
        for token in [tackle.name, rusher.name, "3 charted snaps"] { XCTAssertTrue(file.reviewNote?.contains(token) == true) }
    }

    func testSeasonArchiveLinksMatchIndividualLookupsAndStopWhenCancelled() throws {
        var career = Career(seed: 211)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        let own = try XCTUnwrap(career.schedule.first { $0.includes(club) })
        let others = career.clubs.map(\.id).filter { $0 != club }
        let playoff = Fixture(id: 282, week: 21, home: others[0], away: others[1])
        func fileScores(in career: inout Career, points: Int) {
            for fixture in [own, playoff] {
                var game = GameRecord(homeID: fixture.home, awayID: fixture.away)
                game.homePoints = points
                game.awayPoints = 17
                career.fileGame(game, fixture: fixture)
            }
        }

        fileScores(in: &career, points: 21)
        fileScores(in: &career, points: 24)
        career.year -= 1
        fileScores(in: &career, points: 31)
        career.year += 1

        let full = try XCTUnwrap(career.seasonArchiveLinks(while: { true }))
        XCTAssertEqual(full.films[own.id], career.archivedGame(for: own))
        XCTAssertEqual(full.films[own.id]?.homePoints, 24)
        XCTAssertEqual(full.boxes[playoff.id], career.opposingPlayoffBook(year: career.year, fixture: playoff.id))
        XCTAssertEqual(full.boxes[playoff.id]?.homePoints, 24)
        XCTAssertNotNil(full.films[own.id]?.gameBook)

        let strip = try XCTUnwrap(career.seasonArchiveLinks(for: [own.id], while: { true }))
        XCTAssertEqual(Set(strip.films.keys), [own.id])
        XCTAssertTrue(strip.boxes.isEmpty)
        let playoffStrip = try XCTUnwrap(career.seasonArchiveLinks(for: [playoff.id], while: { true }))
        XCTAssertEqual(Set(playoffStrip.boxes.keys), [playoff.id])
        XCTAssertTrue(playoffStrip.films.isEmpty)

        var checks = 0
        XCTAssertNil(career.seasonArchiveLinks(while: {
            checks += 1
            return checks < 2
        }))
        XCTAssertEqual(checks, 2)
    }
}
