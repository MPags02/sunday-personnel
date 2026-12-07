import XCTest
@testable import PersonnelCore

final class SeasonStatTableTests: XCTestCase {
    private func passing(_ completions: Int, of attempts: Int, yards: Int, touchdowns: Int, interceptions: Int) -> PlayerLine {
        var line = PlayerLine()
        line.snaps = attempts + 10
        line.attempts = attempts
        line.completions = completions
        line.passYards = yards
        line.passTD = touchdowns
        line.interceptions = interceptions
        return line
    }

    func testPasserRatingFollowsTheNFLFormulaAndItsLimits() throws {
        XCTAssertNil(PlayerLine().passerRating)
        let perfect = try XCTUnwrap(passing(10, of: 10, yards: 200, touchdowns: 3, interceptions: 0).passerRating)
        XCTAssertEqual(perfect, 158.33, accuracy: 0.01)
        let floor = try XCTUnwrap(passing(0, of: 10, yards: 0, touchdowns: 0, interceptions: 5).passerRating)
        XCTAssertEqual(floor, 0, accuracy: 0.001)
        let typical = passing(20, of: 30, yards: 250, touchdowns: 2, interceptions: 1)
        XCTAssertEqual(try XCTUnwrap(typical.passerRating), 100.69, accuracy: 0.01)
        XCTAssertEqual(StatColumn.passerRating.text(typical), "100.7")
        XCTAssertEqual(StatColumn.completionPercentage.text(typical), "66.7")
        XCTAssertEqual(StatColumn.yardsPerAttempt.text(typical), "8.3")
    }

    func testUnrecordedStatisticsStayUnknownInsteadOfZero() {
        var line = PlayerLine()
        line.defensiveSacks = 2.5
        line.pressures = 9
        XCTAssertEqual(StatColumn.sacks.text(line), "2.5")
        XCTAssertNil(StatColumn.tackles.value(line))
        XCTAssertEqual(StatColumn.tackles.text(line), StatColumn.unrecorded)
        XCTAssertEqual(StatColumn.passesDefended.text(line), StatColumn.unrecorded)
        line.recordedTackles = TackleLine(solo: 40, withAssist: 6, assists: 12)
        line.passBreakups = 3
        XCTAssertEqual(StatColumn.tackles.text(line), "58")
        XCTAssertEqual(StatColumn.soloTackles.text(line), "40")
        XCTAssertEqual(StatColumn.passesDefended.text(line), "3")
        XCTAssertTrue(StatGroup.defense.includes(line))
        XCTAssertFalse(StatGroup.passing.includes(line))
    }

    func testClubTablesCountOnlyATradedPlayersGamesForThatClub() throws {
        var career = Career(seed: 39457)
        let runner = career.clubs[2].depth(at: .rb)[0]
        let year = career.year
        career.statistics = [:]
        career.teamStatistics = nil
        var early = PlayerLine(), late = PlayerLine(), current = PlayerLine()
        early.rushes = 100; early.rushYards = 420; early.rushTD = 2; early.snaps = 300
        late.rushes = 80; late.rushYards = 400; late.rushTD = 5; late.snaps = 260
        current.rushes = 50; current.rushYards = 260; current.snaps = 150
        var whole = early
        whole.add(late)
        career.playerHistory = [runner.id: [PlayerSeason(year: year - 1, club: 5, line: whole, name: runner.name,
                                                         position: .rb, splits: [9: early, 5: late])]]
        career.statistics[runner.id] = current
        career.teamStatistics = [2: [runner.id: current]]

        let league = career.seasonStatTable(.rushing, season: year - 1).rows
        let row = try XCTUnwrap(league.first { $0.id == runner.id })
        XCTAssertEqual(row.line.rushYards, 820)
        XCTAssertEqual(Set(row.clubs), [5, 9])
        let former = try XCTUnwrap(career.seasonStatTable(.rushing, season: year - 1, club: 9).rows.first { $0.id == runner.id })
        XCTAssertEqual(former.line.rushYards, 420)
        XCTAssertEqual(former.clubs, [9])
        XCTAssertNil(career.seasonStatTable(.rushing, season: year - 1, club: 2).rows.first { $0.id == runner.id })
        XCTAssertEqual(career.seasonStatTable(.rushing, season: year, club: 2).rows.first { $0.id == runner.id }?.line.rushYards, 260)

        let totals = try XCTUnwrap(career.seasonStatTable(.rushing, season: nil).rows.first { $0.id == runner.id })
        XCTAssertEqual(totals.line.rushYards, 1_080)
        XCTAssertEqual(totals.line.rushTD, 7)
        XCTAssertEqual(career.seasonStatTable(.rushing, season: nil, club: 5).rows.first { $0.id == runner.id }?.line.rushYards, 400)
        XCTAssertTrue(career.seasonStatTable(.passing, season: nil).rows.allSatisfy { $0.id != runner.id })

        let seasons = career.playerStatSeasons(runner.id)
        XCTAssertEqual(seasons.map(\.year), [year - 1, year])
        XCTAssertEqual(seasons.map(\.clubs), [[5, 9], [2]])
        XCTAssertEqual(PlayerStatSeason.total(seasons).rushYards, 1_080)
        XCTAssertEqual(career.statSeasons.prefix(2), [year, year - 1])
    }

    func testRateSortsRankQualifiedPlayersBeforeASmallSample() throws {
        var career = Career(seed: 39457)
        let starter = career.clubs[0].depth(at: .qb)[0], backup = career.clubs[0].depth(at: .qb)[1]
        let year = career.year
        career.teamStatistics = nil
        career.playerHistory = nil
        for index in career.schedule.indices where career.schedule[index].week <= 4 {
            career.schedule[index].homeScore = 20
            career.schedule[index].awayScore = 17
        }
        career.statistics = [starter.id: passing(330, of: 500, yards: 3_900, touchdowns: 28, interceptions: 11),
                             backup.id: passing(1, of: 1, yards: 40, touchdowns: 1, interceptions: 0)]
        let table = career.seasonStatTable(.passing, season: year)
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.sorted(by: .passYards, ascending: false).map(\.id), [starter.id, backup.id])
        let qualifier = try XCTUnwrap(table.qualifier)
        XCTAssertEqual(qualifier.column, .attempts)
        XCTAssertEqual(qualifier.minimum, 56) // 14 attempts in each of four club games.
        XCTAssertEqual(table.sorted(by: .passerRating, ascending: false).map(\.id), [starter.id, backup.id])
        XCTAssertTrue(table.qualifies(table.rows.first { $0.id == starter.id }!))
        XCTAssertFalse(table.qualifies(table.rows.first { $0.id == backup.id }!))
        // A count needs no qualifier, and fewer interceptions sorts first when ascending.
        XCTAssertEqual(table.sorted(by: .interceptions, ascending: true).map(\.id), [backup.id, starter.id])
        XCTAssertTrue(StatColumn.interceptions.lowerIsBetter)
    }

    func testFiledRetireesKeepSeasonTablesRatesAndLeadersIdentical() throws {
        var inline = Career(seed: 39457, rules: LeagueRules(regularSeasonGames: 21))
        let veteran = inline.clubs[3].depth(at: .qb)[0]
        let starter = inline.clubs[2].depth(at: .qb)[0]
        let year = inline.year
        inline.clubs[3].players.removeAll { $0.id == veteran.id }
        inline.retirees = [RetiredPlayer(athlete: veteran, clubID: 3, year: year - 1)]
        let older = passing(260, of: 380, yards: 3_100, touchdowns: 20, interceptions: 9)
        let recent = passing(190, of: 300, yards: 2_500, touchdowns: 22, interceptions: 5)
        let current = passing(32, of: 48, yards: 430, touchdowns: 4, interceptions: 1)
        inline.statistics = [starter.id: current]
        inline.teamStatistics = [2: [starter.id: current]]
        inline.playerHistory = [
            veteran.id: [
                PlayerSeason(year: year - 3, club: 3, line: older, name: veteran.name, position: .qb),
                PlayerSeason(year: year - 1, club: 3, line: recent, name: veteran.name, position: .qb)
            ],
            starter.id: [PlayerSeason(year: year, club: 2, line: current, name: starter.name, position: .qb)]
        ]

        let report = InjuryRecord(year: year - 1, week: 19, club: 3, expectedWeeks: 2, preseason: false,
                                  followUp: .init(position: .qb, otherStarters: nil, adjustment: 0, clearance: "Week 21"))
        inline.injuriesByPlayer = [veteran.id: [report]]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try CareerDisk(directory: folder).save(inline)
        let file = folder.appendingPathComponent(inline.id.uuidString).appendingPathExtension("career")
        let envelope = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: Any])
        XCTAssertEqual(envelope["version"] as? Int, 8)
        let reopened = try CareerDisk(directory: folder).resume(inline.id)
        XCTAssertNil(reopened.notice)
        let filed = reopened.career
        XCTAssertEqual(filed.regularSeasonWeeks, 21)
        XCTAssertEqual(try filed.medicalArchive.filed[veteran.id]?.read(), [report])
        XCTAssertEqual(filed.historyArchive.filed.keys.sorted(), [veteran.id])
        XCTAssertEqual(filed.seasonStatTable(.passing, season: year - 1).qualifier?.minimum, 21 * 14)
        XCTAssertEqual(filed.statSeasons, [year, year - 1, year - 3])
        XCTAssertEqual(filed.statSeasons, inline.statSeasons)
        let years: [Int?] = [year - 3, year - 2, year - 1, year, nil]
        let clubs: [Int?] = [nil, 2, 3]
        for season in years {
            for club in clubs {
                let original = inline.seasonStatTable(.passing, season: season, club: club)
                let archived = filed.seasonStatTable(.passing, season: season, club: club)
                let expected = original.sorted(by: .passerRating, ascending: false)
                let actual = archived.sorted(by: .passerRating, ascending: false)
                XCTAssertEqual(actual.map(\.id), expected.map(\.id))
                XCTAssertEqual(actual.map(\.name), expected.map(\.name))
                XCTAssertEqual(actual.map(\.clubs), expected.map(\.clubs))
                XCTAssertEqual(actual.map(\.line), expected.map(\.line))
                XCTAssertEqual(archived.qualifier?.minimum, original.qualifier?.minimum)
                XCTAssertEqual(actual.map(archived.qualifies), expected.map(original.qualifies))
                let oldLeaders = inline.statLeaders(season: season, club: club)
                let newLeaders = filed.statLeaders(season: season, club: club)
                XCTAssertEqual(newLeaders.map(\.id), oldLeaders.map(\.id))
                XCTAssertEqual(newLeaders.map { $0.rows.map(\.line) }, oldLeaders.map { $0.rows.map(\.line) })
            }
        }
        let retiredRow = try XCTUnwrap(filed.seasonStatTable(.passing, season: year - 3).rows.first)
        XCTAssertEqual(retiredRow.athlete?.id, veteran.id)
        XCTAssertEqual(retiredRow.position, .qb)
        XCTAssertTrue(filed.seasonStatTable(.kicking, season: year - 3).rows.isEmpty)
        let liveLeaders = filed.seasonStatTable(.passing, season: year).rows
        XCTAssertEqual(liveLeaders.first { $0.id == starter.id }?.line.passYards, 430)
    }

    func testSupersededStatsAndLeadersStopBetweenArchivedPlayers() throws {
        var career = Career(seed: 39457)
        career.statistics = [:]
        career.playerHistory = nil
        let firstYear = career.year - 2
        let first = PlayerSeason(year: firstYear, club: 0,
                                 line: passing(20, of: 30, yards: 240, touchdowns: 2, interceptions: 1))
        let second = PlayerSeason(year: firstYear + 1, club: 1,
                                  line: passing(22, of: 35, yards: 270, touchdowns: 3, interceptions: 0))
        career.historyArchive.filed = [
            100_001: try XCTUnwrap(FiledPlayerSeasons([first])),
            100_002: try XCTUnwrap(FiledPlayerSeasons([second])),
        ]

        var checks = 0
        func cancelAfterOneArchivedPlayer() throws {
            checks += 1
            if checks == 3 { throw CancellationError() }
        }

        var openedPlayers: [Int] = []
        XCTAssertThrowsError(try career.historyArchive.visit(in: nil, while: {
            if !openedPlayers.isEmpty { throw CancellationError() }
            return true
        }) { id, _ in openedPlayers.append(id) }) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(openedPlayers.count, 1)

        XCTAssertThrowsError(try career.seasonStatTable(.passing, season: nil,
                                                        checkingCancellation: cancelAfterOneArchivedPlayer)) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(checks, 3)
        checks = 0
        XCTAssertThrowsError(try career.statLeaders(season: nil, checkingCancellation: cancelAfterOneArchivedPlayer)) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(checks, 3)

        checks = 0
        XCTAssertThrowsError(try career.leagueLeaders(in: nil, for: .passing,
                                                       checkingCancellation: cancelAfterOneArchivedPlayer)) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(checks, 3)
        let topPlayers = career.leagueLeaders(in: nil, for: .passing, checkingCancellation: {})
        XCTAssertEqual(topPlayers.map(\.id), [100_002, 100_001])
        XCTAssertEqual(topPlayers.map(\.total), [270, 240])

        let newTable = career.seasonStatTable(.passing, season: firstYear + 1)
        XCTAssertEqual(newTable.rows.map(\.id), [100_002])
        let newLeaders = career.statLeaders(season: firstYear)
        XCTAssertEqual(newLeaders.first { $0.category.column == .passYards }?.rows.map(\.id), [100_001])
    }

    func testRateQualificationUsesShortAndLongCustomCalendars() throws {
        for games in [8, 21] {
            var career = Career(seed: 39457, rules: LeagueRules(regularSeasonGames: games))
            let starter = career.clubs[0].depth(at: .qb)[0]
            let year = career.year
            let seasonAttempts = games * 14
            let line = passing(seasonAttempts / 2, of: seasonAttempts, yards: 1_000, touchdowns: 8, interceptions: 4)
            career.history = []
            career.playerHistory = [starter.id: [
                PlayerSeason(year: year - 1, club: 0, line: line, name: starter.name, position: .qb),
            ]]
            career.teamStatistics = nil
            career.statistics = [starter.id: line]

            for index in career.schedule.indices where career.schedule[index].week <= 3 {
                career.schedule[index].homeScore = 20
                career.schedule[index].awayScore = 17
            }
            XCTAssertEqual(career.seasonStatTable(.passing, season: year).qualifier?.minimum, 42)
            XCTAssertEqual(career.seasonStatTable(.passing, season: nil).qualifier?.minimum, seasonAttempts + 42)

            for index in career.schedule.indices {
                career.schedule[index].homeScore = 20
                career.schedule[index].awayScore = 17
            }
            let playoffID = try XCTUnwrap(career.schedule.map(\.id).max()) + 1
            career.schedule.append(Fixture(id: playoffID, week: career.firstPlayoffWeek, home: 0, away: 1,
                                           homeScore: 20, awayScore: 17))

            let data = try JSONEncoder().encode(career)
            let reopened = try JSONDecoder().decode(Career.self, from: data)
            for season in [year - 1, year] {
                let table = reopened.seasonStatTable(.passing, season: season, club: 0)
                XCTAssertEqual(table.qualifier?.minimum, seasonAttempts)
                XCTAssertTrue(table.qualifies(try XCTUnwrap(table.rows.first)))
            }
            let careerTable = reopened.seasonStatTable(.passing, season: nil)
            XCTAssertEqual(careerTable.qualifier?.minimum, seasonAttempts * 2)
            XCTAssertTrue(careerTable.qualifies(try XCTUnwrap(careerTable.rows.first)))
        }
    }

    func testRateQualificationDefaultsToSeventeenGamesOnLegacySaves() throws {
        let career = Career(seed: 39457)
        let data = try JSONEncoder().encode(career)
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(saved["customGameCount"])
        let restored = try JSONDecoder().decode(Career.self, from: data)
        XCTAssertEqual(restored.seasonStatTable(.passing, season: restored.year - 1).qualifier?.minimum, 238)
    }

    func testEveryGroupKeepsItsTableColumnsAndDefaultSortAmongItsColumns() {
        for group in StatGroup.allCases {
            XCTAssertTrue(group.tableColumns.allSatisfy(group.columns.contains), group.label)
            XCTAssertTrue(group.columns.contains(group.defaultSort), group.label)
            XCTAssertLessThanOrEqual(group.tableColumns.count, 5, group.label)
        }
        XCTAssertEqual(Set(StatGroup.allCases.flatMap(\.columns)).count, StatColumn.allCases.count)
        var line = PlayerLine()
        line.rushes = 4
        line.targets = 2
        XCTAssertEqual(StatGroup.groups(for: .wr, lines: [line]), [.receiving, .rushing])
        XCTAssertEqual(StatGroup.groups(for: .qb, lines: [line]), [.rushing, .receiving])
    }

    func testTeamLeadersComeFromThatClubsGamesAndSkipEmptyCategories() throws {
        var career = Career(seed: 39457)
        let year = career.year
        let ours = career.clubs[0].depth(at: .rb)[0], theirs = career.clubs[1].depth(at: .rb)[0]
        career.playerHistory = nil
        career.teamStatistics = nil
        var big = PlayerLine(), small = PlayerLine()
        big.rushes = 200; big.rushYards = 1_000; big.snaps = 500
        small.rushes = 60; small.rushYards = 250; small.snaps = 200
        career.statistics = [theirs.id: big, ours.id: small]
        let league = career.statLeaders(season: year)
        let rushing = try XCTUnwrap(league.first { $0.category.column == .rushYards })
        XCTAssertEqual(rushing.rows.map(\.id), [theirs.id, ours.id])
        XCTAssertNil(league.first { $0.category.column == .passYards })
        XCTAssertNil(league.first { $0.category.column == .rushTouchdowns })
        let team = career.statLeaders(season: year, club: 0)
        XCTAssertEqual(team.first { $0.category.column == .rushYards }?.rows.map(\.id), [ours.id])
        XCTAssertTrue(StatLeaderCategory.all.allSatisfy { $0.group.columns.contains($0.column) && !$0.column.isRate })
    }
}
