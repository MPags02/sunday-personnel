import XCTest
@testable import PersonnelCore

final class LeagueLeaderTests: XCTestCase {
    func testPlayerFileIncludesCleanProtectionAndSpecialTeamsAppearancesOutsideTheLeaders() throws {
        var career = Career(seed: 39457)
        let tackle = career.clubs[0].depth(at: .ot)[0]
        let unused = career.clubs[0].depth(at: .ot)[1]
        var line = PlayerLine(), film = FilmCounts(), protection = SackProtection()
        protection.record(sack: false)
        film.sackProtection = protection
        line.snaps = 1
        line.film = film
        var game = GameRecord(homeID: 0, awayID: 1)
        game.players[tackle.id] = line
        let first = Fixture(id: 0, week: 1, home: 0, away: 1)
        let clean = try XCTUnwrap(LeagueGameStats(game, year: career.year, fixture: first, homeRoster: [tackle.id]))
        line.film = nil
        line.specialSnaps = 1
        game.players[tackle.id] = line
        let second = Fixture(id: 16, week: 2, home: 0, away: 1)
        let appearance = try XCTUnwrap(LeagueGameStats(game, year: career.year, fixture: second, homeRoster: []))
        career.leagueGameStats = [clean, appearance]
        let rows = career.appearances(for: tackle, season: career.year)
        XCTAssertEqual(rows.map(\.club), [1, 0])
        XCTAssertEqual(rows.map { $0.valueLabel(for: nil) }, ["Played", "0 sacks allowed · 1 charted pass block"])
        XCTAssertEqual(rows[1].gameFacts(for: nil).first?.label, "Pass protection")
        XCTAssertTrue(career.appearances(for: unused, season: career.year).isEmpty)
        XCTAssertTrue(career.leagueLeaders(in: career.year, for: .sacksAllowed).isEmpty)
    }

    func testPersonalGameLogShowsTheSelectedYearsRecordedDefensiveTackles() throws {
        var game = Career(seed: 39457)
        try game.acceptJob(game.openings[0])
        let id = game.clubs[0].depth(at: .lb)[0].id
        let year = game.year
        var current = PlayerLine(), prior = PlayerLine(), special = PlayerLine()
        current.snaps = 902
        prior.snaps = 1_017
        special.snaps = 43
        current.recordedTackles = TackleLine(solo: 86, withAssist: 3)
        prior.recordedTackles = TackleLine(solo: 102, withAssist: 2, assists: 1, puntReturnStops: 4)
        special.recordedTackles = TackleLine(puntReturnStops: 3)
        game.statistics[id] = current
        game.playerHistory = [id: [PlayerSeason(year: year - 2, club: 6, line: special),
                                   PlayerSeason(year: year - 1, club: 12, line: prior)]]
        game.market?.lastSeason[id] = current
        game.leagueGameStats = nil
        XCTAssertEqual(game.playerGameLogHeading(for: id, season: year),
                       "\(year) regular season · Recorded tackles · 89 · 86 solo · 3 with help")
        XCTAssertEqual(game.playerGameLogHeading(for: id, season: year - 1),
                       "\(year - 1) regular season · Recorded tackles · 105 · 102 solo · 2 with help · 1 assist")
        XCTAssertEqual(game.playerGameLogHeading(for: id, season: year - 2), "\(year - 2) regular season")
        game.playerHistory = nil
        XCTAssertEqual(game.playerGameLogHeading(for: id, season: year - 1),
                       "\(year - 1) regular season · Recorded tackles · 89 · 86 solo · 3 with help")
        game.market?.lastSeason[id] = PlayerLine()
        XCTAssertEqual(game.playerGameLogHeading(for: id, season: year - 1), "\(year - 1) regular season · 0 snaps")
        XCTAssertEqual(game.playerGameLogHeading(for: id, season: year - 3), "\(year - 3) regular season")
    }

    func testLeagueGameLogReopensWithTrueZeroNegativeYardsAndClubAtTheTime() throws {
        var league = Career(seed: 39457)
        let player = league.clubs[1].players[0].id
        var line = PlayerLine(), film = FilmCounts(), sample = SackProtection()
        sample.record(sack: false)
        film.sackProtection = sample
        line.film = film
        line.snaps = 1
        line.rushYards = -2
        var game = GameRecord(homeID: 1, awayID: 2)
        game.players[player] = line
        game.homePoints = 14
        game.awayPoints = 10
        let first = Fixture(id: 1, week: 1, home: 1, away: 2)
        let second = Fixture(id: 32, week: 3, home: 1, away: 2)
        let old = try XCTUnwrap(LeagueGameStats(game, year: league.year, fixture: first, homeRoster: [player]))
        line.film = nil
        line.rushYards = 9
        game.players[player] = line
        let next = try XCTUnwrap(LeagueGameStats(game, year: league.year, fixture: second, homeRoster: []))
        league.leagueGameStats = [old, next]

        let stored = try PropertyListEncoder().encode(league)
        let reopened = try PropertyListDecoder().decode(Career.self, from: stored)
        XCTAssertEqual(reopened.leagueGameStats, league.leagueGameStats)
        let weeks = reopened.leaderGames(for: player, season: league.year, stat: .rushing)
        XCTAssertEqual(weeks.map(\.week), [3, 1])
        XCTAssertEqual(weeks.map(\.value), [9, -2])
        XCTAssertEqual(weeks.map(\.club), [2, 1])
        XCTAssertEqual(weeks[0].resultLabel(in: reopened), "L 10–14 at " + league.clubs[1].name)
        let protection = reopened.leaderGames(for: player, season: nil, stat: .sacksAllowed)
        XCTAssertEqual(protection.map(\.week), [1])
        XCTAssertEqual(protection.first?.valueLabel(for: .sacksAllowed), "0 sacks allowed · 1 charted pass block")
        XCTAssertTrue(reopened.leaderGames(for: -1, season: nil, stat: .passing).isEmpty)
        XCTAssertTrue(reopened.leaderGames(for: player, season: 2025, stat: .rushing).isEmpty)
        league.archiveLeagueGames()
        XCTAssertNil(league.leagueGameStats)
        XCTAssertEqual(league.leagueGameSeasons?[league.year]?.count, 2)
        let historical = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(league))
        let filedRows = historical.leaderGames(for: player, season: nil, stat: .rushing)
        XCTAssertEqual(filedRows.map(\.value), [9, -2])

        var checkpoints = 0
        XCTAssertThrowsError(try historical.leaderGames(for: player, season: nil, stat: .rushing) {
            checkpoints += 1
            // The request and the filed page precede the first game's line.
            if checkpoints == 3 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checkpoints, 3)

        checkpoints = 0
        let refreshed = historical.leaderGames(for: player, season: nil, stat: .rushing, checkingCancellation: {
            checkpoints += 1
        })
        XCTAssertEqual(refreshed.map(\.id), filedRows.map(\.id))
        XCTAssertEqual(refreshed.map(\.value), filedRows.map(\.value))
        XCTAssertGreaterThanOrEqual(checkpoints, filedRows.count + 3)
    }

    func testLeagueGameStatStreamReadsSparseSignedAndUnknownCounts() throws {
        let counts = ["passing": [20: 130], "rushing": [10: -7, 30: 42], "unknownFuture": [:]]
        let names = ["passing", "rushTD", "rushing", "unknownFuture"]
        let players = [10, 20, 30]
        let statIndices = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
        let playerIndices = Dictionary(uniqueKeysWithValues: players.enumerated().map { ($1, $0) })
        let bytes = try XCTUnwrap(LeagueGameStatStream.encode(counts, statIndices: statIndices, playerIndices: playerIndices))
        XCTAssertEqual(bytes, Data([3, 0, 1, 1, 132, 2, 2, 2, 0, 13, 2, 84, 3, 0]))
        XCTAssertEqual(LeagueGameStatStream.decode(bytes, statNames: names, players: players), counts)

        let limits = ["rushing": [10: Int.min, 30: Int.max]]
        let signed = try XCTUnwrap(LeagueGameStatStream.encode(limits, statIndices: statIndices, playerIndices: playerIndices))
        XCTAssertEqual(LeagueGameStatStream.decode(signed, statNames: names, players: players), limits)
        XCTAssertNil(LeagueGameStatStream.decode(Data(bytes.dropLast()), statNames: names, players: players))
        XCTAssertNil(LeagueGameStatStream.decode(bytes + Data([0]), statNames: names, players: players))
        XCTAssertNil(LeagueGameStatStream.decode(bytes, statNames: names, players: [10]))
    }

    func testLegacyCountFastPathPreservesExactIntegersAndRejectsOtherShapes() throws {
        let counts: LeagueGameStatStream.Counts = [
            "rushing": [10: -7, 20: 0, 30: 42],
            "futureMetric": [10: Int.min, 20: Int.max],
            "empty": [:],
        ]
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        XCTAssertEqual(LeagueGameStatStream.decodeLegacyCounts(try encoder.encode(counts)), counts)

        let otherValues: [[String: NSObject]] = [
            ["10": NSNumber(value: true)],
            ["10": NSNumber(value: 1.25)],
            ["10": NSNumber(value: UInt64.max)],
            ["not-a-player": NSNumber(value: 1)],
            ["10": NSNumber(value: 1), "010": NSNumber(value: 2)],
        ]
        for values in otherValues {
            let alternate = try PropertyListSerialization.data(fromPropertyList: ["rushing": values], format: .binary, options: 0)
            XCTAssertNil(LeagueGameStatStream.decodeLegacyCounts(alternate))
        }
        encoder.outputFormat = .xml
        XCTAssertNil(LeagueGameStatStream.decodeLegacyCounts(try encoder.encode(counts)))
    }

    func testCompressedLeaguePagesKeepTheLegacyDataOnDisk() throws {
        struct LegacyPage: Codable, Equatable {
            let count: Int
            let data: Data
        }
        let games = try (0..<272).map { index in
            let fixture = Fixture(id: index, week: 1 + index / 16, home: 1, away: 2)
            var game = GameRecord(homeID: 1, awayID: 2)
            var passing = PlayerLine()
            passing.snaps = 1
            passing.passYards = index
            game.players[10] = passing
            return try XCTUnwrap(LeagueGameStats(game, year: 2025, fixture: fixture, homeRoster: [10]))
        }
        let binary = PropertyListEncoder()
        binary.outputFormat = .binary
        let raw = try binary.encode(games)
        XCTAssertGreaterThan(raw.count, 4_096)
        let legacy = LegacyPage(count: games.count, data: raw)
        let decoder = PropertyListDecoder()
        let restored = try decoder.decode(ArchivedLeagueGames.self, from: binary.encode(legacy))
        let recorded = try XCTUnwrap(ArchivedLeagueGames(games))
        XCTAssertEqual(restored, recorded)
        XCTAssertEqual(restored.read(), games)
        XCTAssertEqual(try decoder.decode(LegacyPage.self, from: binary.encode(restored)), legacy)
        let written = try decoder.decode(LegacyPage.self, from: binary.encode(recorded))
        XCTAssertEqual(written.count, 272)
        XCTAssertEqual(try decoder.decode([LeagueGameStats].self, from: written.data), games)

        // A harmless marker distinguishes the previous indexed bytes from a fresh conversion.
        let filed = recorded.filingCounts()
        XCTAssertTrue(filed.hasIndexedCounts)
        let filedBytes = try decoder.decode(LegacyPage.self, from: binary.encode(filed))
        var markedFields = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: filedBytes.data, format: nil) as? [String: Any]
        )
        markedFields["retainedWhenRefiling"] = true
        let marked = try PropertyListSerialization.data(fromPropertyList: markedFields, format: .binary, options: 0)
        let signature = (CareerArchivePage.checksum(of: marked) ^ UInt64(games.count)) &* 1_099_511_628_211
        let markedPage: [String: Any] = ["count": games.count, "data": marked, "indexedChecksum": signature]
        let markedEnvelope = try PropertyListSerialization.data(fromPropertyList: markedPage, format: .binary, options: 0)
        let cached = try decoder.decode(ArchivedLeagueGames.self, from: markedEnvelope)
        let reordered = Array(games.reversed())
        let changed = try XCTUnwrap(ArchivedLeagueGames(reordered))
        let current = [2025: recorded, 2026: changed]
        let previous = [2025: restored, 2026: restored]
        var cacheReads = 0
        let reused = ArchivedLeagueGames.filingCounts(in: current, matching: previous) {
            cacheReads += 1
            return [2025: cached, 2026: cached]
        }
        XCTAssertEqual(cacheReads, 1)
        XCTAssertEqual(reused[2025]?.read(), games)
        XCTAssertEqual(reused[2026]?.read(), reordered)
        let reusedBytes = try decoder.decode(LegacyPage.self, from: binary.encode(XCTUnwrap(reused[2025])))
        XCTAssertEqual(reusedBytes.data, marked)
        _ = ArchivedLeagueGames.filingCounts(in: [2026: changed], matching: previous) {
            XCTFail("Changing a season's bytes must skip the previous archive")
            return [:]
        }

        // Exercise the bounded filing path with reused, changed, already indexed, and unreadable pages.
        let invalidWire = LegacyPage(count: games.count, data: Data([0]))
        let invalid = try decoder.decode(ArchivedLeagueGames.self, from: binary.encode(invalidWire))
        var mature = Dictionary(uniqueKeysWithValues: (2016...2024).map { ($0, recorded) })
        mature[2025] = recorded
        mature[2026] = changed
        mature[2027] = filed
        mature[2028] = invalid
        let parallel = ArchivedLeagueGames.filingCounts(in: mature, matching: previous) { [2025: cached] }
        XCTAssertEqual(parallel.keys.sorted(), mature.keys.sorted())
        for (year, original) in mature {
            let result = try XCTUnwrap(parallel[year])
            let expected = year == 2025 ? cached : original.filingCounts()
            let resultWire = try decoder.decode(LegacyPage.self, from: binary.encode(result))
            let expectedWire = try decoder.decode(LegacyPage.self, from: binary.encode(expected))
            XCTAssertEqual(resultWire, expectedWire, "Filing changed the page for \(year)")
            XCTAssertEqual(result.hasIndexedCounts, expected.hasIndexedCounts, "Filing changed the format for \(year)")
        }
    }

    func testGameRecordsRankLiveAndArchivedSeasonPagesTogether() throws {
        var career = Career(seed: 39457)
        let passer = career.clubs[1].depth(at: .qb)[0]
        func line(year: Int, week: Int, yards: Int, points: Int) throws -> LeagueGameStats {
            var game = GameRecord(homeID: 1, awayID: 2)
            var player = PlayerLine()
            player.snaps = 1
            player.passYards = yards
            game.players[passer.id] = player
            game.homePoints = points
            game.awayPoints = 10
            let fixture = Fixture(id: week, week: week, home: 1, away: 2)
            return try XCTUnwrap(LeagueGameStats(game, year: year, fixture: fixture, homeRoster: [passer.id]))
        }

        let earliest = try line(year: career.year - 2, week: 3, yards: 320, points: 31)
        let earlier = try line(year: career.year - 1, week: 2, yards: 320, points: 31)
        career.leagueGameStats = [earliest, earlier]
        career.archiveLeagueGames()
        career.leagueGameStats = [
            try line(year: career.year, week: 1, yards: 320, points: 31),
            try line(year: career.year, week: 2, yards: 340, points: 28)
        ]

        let leaders = career.recordBook(.passYards, span: .game, club: 1, limit: 2)
        XCTAssertEqual(leaders.map(\.year), [career.year, earliest.year])
        XCTAssertEqual(leaders.map(\.value), [340, 320])
        XCTAssertEqual(leaders.map(\.name), [passer.name, passer.name])
        XCTAssertEqual(leaders.map(\.position), [.qb, .qb])
        XCTAssertTrue(career.recordBook(.passYards, span: .game, club: 2).isEmpty)
        let scoring = career.teamRecords(club: 1).first { $0.title == "Most points in a game" }
        XCTAssertEqual(scoring?.year, earliest.year)
        XCTAssertEqual(scoring?.detail, "31–10 vs \(career.clubs[2].name) · Week 3")
        let gameLog = career.leaderGames(for: passer.id, season: earliest.year, stat: .passing)
        XCTAssertEqual(gameLog.map(\.value), [320])

        var checkpoints = 0
        XCTAssertThrowsError(try career.recordBook(.passYards, span: .game, club: 1, limit: 2) {
            checkpoints += 1
            // The live page has two games. Stop before opening the first archived page.
            if checkpoints == 5 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checkpoints, 5)
        XCTAssertEqual(career.recordBook(.passYards, span: .game, club: 1, limit: 2), leaders)

        // Give the live page enough entries to fill several ranking batches. The older tie still wins.
        let moreGames = try (3...17).map { week in
            try line(year: career.year, week: week, yards: 320 - week, points: 20)
        }
        career.leagueGameStats?.append(contentsOf: moreGames)
        let all = career.recordBook(.passYards, span: .game, club: 1, limit: .max)
        XCTAssertEqual(all.count, 19)
        for club: Int? in [nil, 1, 2] {
            let grouped = career.categorizedGameRecords(club: club, limit: 2, checkingCancellation: {})
            for category in RecordCategory.allCases {
                XCTAssertEqual(grouped[category], career.recordBook(category, span: .game, club: club, limit: 2))
            }
        }
        XCTAssertEqual(Array(all.prefix(2)), leaders)
        for limit in [0, 1, 2, 3, 10, 19] {
            XCTAssertEqual(career.recordBook(.passYards, span: .game, club: 1, limit: limit), Array(all.prefix(limit)))
        }
    }

    func testOldFeaturedGamesAndNewLeagueRecordsShareOneLog() throws {
        var game = Career(seed: 21563)
        let job = try XCTUnwrap(game.openings.first)
        try game.acceptJob(job)
        try game.advanceWeek()
        let bookEntry = try XCTUnwrap(game.previousClubGame(job))
        let book = try XCTUnwrap(bookEntry.gameBook?.read())
        let lineman = try XCTUnwrap((book.home + book.away).first(where: { ($0.line.film?.sackProtection?.sets ?? 0) > 0 }))
        let archived = game.leaderGames(for: lineman.id, season: game.year, stat: .sacksAllowed)
        XCTAssertEqual(archived.count, 1)
        let participants = Set((book.home + book.away).map(\.id))
        let leader = try XCTUnwrap(game.leagueLeaders(in: game.year, for: .passing).first { participants.contains($0.id) })
        let recorded = game.leaderGames(for: leader.id, season: game.year, stat: .passing)
        XCTAssertNil(game.leaderGameCoverage(for: leader, season: game.year, games: recorded))
        game.leagueGameStats = nil
        let old = game.leaderGames(for: lineman.id, season: nil, stat: .sacksAllowed)
        XCTAssertEqual(old.map(\.value), archived.map(\.value))
        XCTAssertEqual(old.map(\.passBlocks), archived.map(\.passBlocks))
        let saved = game.leaderGames(for: leader.id, season: game.year, stat: .passing)
        XCTAssertEqual(game.leaderGameCoverage(for: leader, season: game.year, games: saved), "1 game on file · Earlier weeks cover featured games only.")
        try game.advanceWeek()
        let secondEntry = try XCTUnwrap(game.previousClubGame(job))
        XCTAssertEqual(secondEntry.week, 2)
        let secondBook = try XCTUnwrap(secondEntry.gameBook?.read())
        let earlier = Set((book.home + book.away).filter { ($0.line.film?.sackProtection?.sets ?? 0) > 0 }.map(\.id))
        let both = try XCTUnwrap((secondBook.home + secondBook.away).first {
            earlier.contains($0.id) && ($0.line.film?.sackProtection?.sets ?? 0) > 0
        })
        XCTAssertEqual(game.leaderGames(for: both.id, season: nil, stat: .sacksAllowed).map(\.week), [2, 1])
        game.year += 1
        XCTAssertNil(game.previousClubGame(job))
    }

    func testSeasonAndCareerRecordsMatchIndividualQueriesOnFiledAndLiveYears() throws {
        var game = Career(seed: 31)
        let first = game.clubs[0].depth(at: .qb)[0]
        let second = game.clubs[1].depth(at: .qb)[0]
        var early = PlayerLine(), late = PlayerLine(), live = PlayerLine()
        early.passYards = 120
        early.passTD = 2
        late.passYards = -10
        late.rushYards = 45
        live.passYards = 120
        live.rushTD = 1
        let filed = PlayerSeason(year: game.year - 1, club: 0, line: early, name: first.name, position: .qb)
        let transferred = PlayerSeason(year: game.year - 1, club: 1, line: late, name: second.name, position: .qb,
                                       splits: [0: late, 1: early])
        game.historyArchive.filed[first.id] = try XCTUnwrap(FiledPlayerSeasons([filed]))
        game.historyArchive.active = [second.id: [transferred]]
        game.statistics = [first.id: live, second.id: late]
        game.teamStatistics = [0: [first.id: early], 1: [first.id: live, second.id: late]]

        for club: Int? in [nil, 0, 1] {
            let grouped = game.seasonAndCareerRecords(club: club, limit: 2, checkingCancellation: {})
            for span in [RecordSpan.season, .career] {
                for category in RecordCategory.allCases {
                    XCTAssertEqual(grouped[span]?[category], game.recordBook(category, span: span, club: club, limit: 2))
                }
            }
        }
        var checkpoints = 0
        XCTAssertThrowsError(try game.seasonAndCareerRecords(club: nil) {
            checkpoints += 1
            if checkpoints == 3 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checkpoints, 3)
    }

    func testTransferredPlayerAndTiedLeaderKeepTheirTotalsAfterRollover() {
        var game = Career(seed: 31)
        let first = game.clubs[0].depth(at: .qb)[0]
        let second = game.clubs[1].depth(at: .qb)[0]
        var early = PlayerLine(), late = PlayerLine(), total = PlayerLine()
        early.passYards = 120
        late.passYards = 80
        total.passYards = 200
        game.playerHistory = [first.id: [PlayerSeason(year: 2025, club: 0, line: early)]]
        game.statistics = [first.id: total, second.id: total]
        game.teamStatistics = [0: [first.id: early], 1: [first.id: late, second.id: total]]

        let season = game.leagueLeaders(in: 2026, for: .passing)
        XCTAssertEqual(season.map(\.rank), [1, 1])
        XCTAssertEqual(season.map(\.id), [first.id, second.id].sorted())
        let before = game.leagueLeaders(in: nil, for: .passing)
        XCTAssertEqual(before.map(\.total), [320, 200])
        XCTAssertEqual(before[0].contributions.map(\.total), [120, 80, 120])
        XCTAssertEqual(before[0].contributions.map(\.club), [0, 1, 0])

        game.archiveStatistics()
        let archived = game.leagueLeaders(in: nil, for: .passing)
        XCTAssertEqual(archived.map(\.total), before.map(\.total))
        XCTAssertEqual(archived[0].contributions.map(\.year), [2026, 2026, 2025])
        game.year = 2027
        game.statistics = [:]
        game.teamStatistics = [:]
        XCTAssertTrue(game.leagueLeaders(in: 2027, for: .passing).isEmpty)
        XCTAssertEqual(game.leagueLeaders(in: 2026, for: .passing).map(\.total), [200, 200])
        XCTAssertEqual(game.leagueLeaders(in: nil, for: .passing)[0].name, first.name)
    }
}
