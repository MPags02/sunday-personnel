import XCTest
@testable import PersonnelCore

/// Custom league rules and the league editor (#279).
final class LeagueEditorTests: XCTestCase {
    private func playSeasonAndOffseason(_ career: inout Career, user: Int) throws {
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            let board = try XCTUnwrap(career.draft)
            let player = try XCTUnwrap(board.board.filter { $0.teamID == nil }.max {
                $0.report(observer: user).high == $1.report(observer: user).high ? $0.id > $1.id
                    : $0.report(observer: user).high < $1.report(observer: user).high
            })
            try career.chooseProspect(player.id)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
    }

    private func assertLegalRosters(_ career: Career, limit: Int, cap: Int, file: StaticString = #filePath, line: UInt = #line) throws {
        let market = try XCTUnwrap(career.market, file: file, line: line)
        XCTAssertEqual(market.cap, cap, file: file, line: line)
        XCTAssertEqual(career.activeRosterLimit, limit, file: file, line: line)
        for club in career.clubs {
            XCTAssertEqual(club.players.count, limit, club.name, file: file, line: line)
            XCTAssertGreaterThanOrEqual(market.capRoom(for: club), 0, "\(club.name) committed \(market.committed(club)) of \(market.adjustedCap(for: club.id))", file: file, line: line)
            for position in Position.allCases {
                XCTAssertGreaterThanOrEqual(club.depth(at: position).count, position.minimumRosterDepth, "\(club.name) \(position)", file: file, line: line)
            }
        }
    }

    func testStandardRulesRecordNothingNewAndOlderSavesReadAsStandard() throws {
        let career = Career(seed: 44)
        XCTAssertEqual(career.leagueRules, .standard)
        XCTAssertNil(career.market?.customActiveRoster)
        XCTAssertFalse(career.isCustomLeague)
        XCTAssertFalse(career.isEdited)
        XCTAssertTrue(career.isStudyEligible)
        let encoded = String(decoding: try JSONEncoder().encode(career), as: UTF8.self)
        XCTAssertFalse(encoded.contains("customActiveRoster"))
        XCTAssertFalse(encoded.contains("customGameCount"))
        XCTAssertFalse(encoded.contains("editorLog"))
        XCTAssertEqual(try JSONDecoder().decode(Career.self, from: Data(encoded.utf8)), career)
    }

    func testRulesStayInsideTheSupportedBands() {
        XCTAssertEqual(LeagueRules(salaryCap: 90_000, activeRoster: 30).clamped, LeagueRules(salaryCap: 200_000, activeRoster: 46))
        XCTAssertEqual(LeagueRules(salaryCap: 999_000, activeRoster: 70).clamped, LeagueRules(salaryCap: 320_000, activeRoster: 55))
        XCTAssertEqual(LeagueRules(salaryCap: 233_400, activeRoster: 50).clamped.salaryCap, 235_000)
        XCTAssertEqual(LeagueRules.standard.summary, "Standard league rules")
        XCTAssertEqual(LeagueRules(salaryCap: 220_000, activeRoster: 48).summary, "Custom league: $220 million cap · 48-player rosters")
    }

    func testScheduleLengthDefaultsForOlderRulesAndRoundTripsWhenCustomized() throws {
        let older = Data(#"{"salaryCap":220000,"activeRoster":48}"#.utf8)
        var rules = try JSONDecoder().decode(LeagueRules.self, from: older)
        XCTAssertEqual(rules.regularSeasonGames, 17)
        rules.regularSeasonGames = 9
        XCTAssertEqual(rules.summary, "Custom league: $220 million cap · 48-player rosters · 9-game seasons")
        XCTAssertEqual(try JSONDecoder().decode(LeagueRules.self, from: JSONEncoder().encode(rules)), rules)
        XCTAssertEqual(LeagueRules(regularSeasonGames: 0).clamped.regularSeasonGames, LeagueRules.scheduleRange.lowerBound)
        XCTAssertEqual(LeagueRules(regularSeasonGames: 99).clamped.regularSeasonGames, LeagueRules.scheduleRange.upperBound)
    }

    func testCustomCalendarsBalanceGamesAndVenuesForEveryAllowedLength() {
        let finish = Array(0..<32)
        for count in LeagueRules.scheduleRange {
            let fixtures = CalendarMaker.regularSeason(year: 2028, finish: finish, gamesPerClub: count)
            XCTAssertEqual(fixtures.count, count * 16)
            XCTAssertEqual(Set(fixtures.map(\.id)).count, fixtures.count)
            XCTAssertEqual(fixtures, CalendarMaker.regularSeason(year: 2028, finish: finish, gamesPerClub: count))
            for club in finish {
                let games = fixtures.filter { $0.includes(club) }
                let home = games.count { $0.home == club }
                XCTAssertEqual(games.count, count)
                XCTAssertEqual(Set(games.map(\.week)).count, count)
                XCTAssertLessThanOrEqual(abs(2 * home - count), 1)
            }
        }
        XCTAssertEqual(CalendarMaker.regularSeason(year: 2028, finish: finish),
                       CalendarMaker.regularSeason(year: 2028, finish: finish, gamesPerClub: 17))
    }

    func testStandingsUseTheConfiguredRegularSeasonAndExcludePostseasonGames() {
        for count in [4, 24] {
            let fixtures = CalendarMaker.regularSeason(year: 2028, finish: Array(0..<32), gamesPerClub: count)
            let games = fixtures.map { fixture in
                Fixture(id: fixture.id, week: fixture.week, home: fixture.home, away: fixture.away, homeScore: 14, awayScore: 7)
            } + [Fixture(id: fixtures.count, week: count + 1, home: 0, away: 1, homeScore: 999, awayScore: 0)]
            let table = Standings.table(games, through: count)
            XCTAssertTrue(table.allSatisfy { $0.wins + $0.losses + $0.ties == count })
            XCTAssertEqual(table.reduce(0) { $0 + $1.pointsFor }, fixtures.count * 21)
            let seeds = Standings.seeds(table, conference: 0)
            XCTAssertEqual(seeds.count, 7)
            XCTAssertEqual(Set(seeds).count, 7)
        }
    }

    func testCareerSavesItsScheduleAndUsesTheConfiguredPlayoffDates() throws {
        let rules = LeagueRules(regularSeasonGames: 12)
        let career = Career(seed: 44, rules: rules)
        var restored = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(career))
        XCTAssertEqual(restored, career)
        XCTAssertEqual(restored.leagueRules, rules)
        XCTAssertEqual(restored.schedule.count, 12 * 16)
        XCTAssertEqual(restored.schedule.map(\.week).max(), 12)
        XCTAssertTrue(restored.isCustomLeague)
        XCTAssertEqual(restored.championshipWeek, 16)
        restored.week = 12
        XCTAssertEqual(restored.weekName, "Week 12")
        restored.week += 1
        XCTAssertEqual(restored.weekName, "Wild card")
        restored.week = restored.championshipWeek
        XCTAssertFalse(restored.seasonEnded)
        XCTAssertEqual(restored.weekName, "Championship")
        restored.week += 1
        XCTAssertTrue(restored.seasonEnded)
        XCTAssertEqual(restored.weekName, "Season review")
    }

    func testCustomScheduleAndEditedMarkersSurviveAShelfOpen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        let rules = LeagueRules(regularSeasonGames: 12)
        let settings = CareerSettings(difficulty: .challenging, sandbox: true)
        var career = Career(seed: 44, rules: rules, settings: settings)
        try disk.save(career)
        let original = try disk.shelfOverview(for: career.id)
        XCTAssertTrue(original.checkpoint.contains("Custom league"))
        XCTAssertFalse(original.checkpoint.contains("Edited"))
        XCTAssertEqual(original.settings, settings.label)

        let player = career.clubs[3].players[0]
        var edit = try XCTUnwrap(career.playerEdit(for: player.id))
        edit.name = "Sam Editor"
        try career.applyPlayerEdit(player.id, edit)
        try disk.save(career)
        disk.closeSession()

        let edited = try disk.shelfOverview(for: career.id)
        XCTAssertTrue(edited.checkpoint.contains("Custom league · Edited"))
        XCTAssertEqual(edited.settings, original.settings)
        XCTAssertEqual(try disk.load(career.id).leagueRules, rules)
    }

    func testShortCalendarCarriesThroughTwoSeasonsAndArchivesRegularGames() throws {
        let rules = LeagueRules(regularSeasonGames: 4)
        var career = Career(seed: 3_141, rules: rules)
        let user = try XCTUnwrap(career.openings.first)
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        for _ in 0..<2 {
            let year = career.year
            try playSeasonAndOffseason(&career, user: user)
            let season = try XCTUnwrap(career.history.last)
            XCTAssertEqual(season.year, year)
            XCTAssertEqual(career.year, year + 1)
            XCTAssertEqual(career.week, 1)
            XCTAssertEqual(career.leagueRules, rules)
            XCTAssertEqual(career.schedule.count, 4 * 16)
            XCTAssertTrue(season.standings.allSatisfy { $0.wins + $0.losses + $0.ties == 4 })
            XCTAssertEqual(career.leagueGameSeasons?[year]?.count, 4 * 16)
            XCTAssertEqual(career.recordedPlayoffGames(in: year).count, 13)
            XCTAssertTrue(career.recordedPlayoffGames(in: year).contains { $0.result.week == 8 })
        }
    }

    func testGeneratedRostersFitACustomLimitFromTheirOwnStream() {
        var random = RandomSource(seed: 902)
        var names = Set<String>()
        let standard = (0..<4).map { RosterFactory.club(id: $0, name: "Club \($0)", firstPlayerID: $0 * 100 + 1, random: &random, usedNames: &names) }
        var small = standard, large = standard, same = standard
        Career.fitGeneratedRosters(&small, to: 48, seed: 902)
        Career.fitGeneratedRosters(&large, to: 55, seed: 902)
        Career.fitGeneratedRosters(&same, to: 53, seed: 902)
        XCTAssertEqual(same, standard)
        XCTAssertTrue(small.allSatisfy { $0.players.count == 48 })
        XCTAssertTrue(large.allSatisfy { $0.players.count == 55 })
        // Trimming takes only depth: each club keeps its standard starters and its minimum depth.
        for (base, trimmed) in zip(standard, small) {
            for position in Position.allCases {
                XCTAssertEqual(trimmed.depth(at: position).first?.id, base.depth(at: position).first?.id)
                XCTAssertGreaterThanOrEqual(trimmed.depth(at: position).count, position.minimumRosterDepth)
            }
        }
        // Added players keep every id unique and inside the club's own block.
        let ids = large.flatMap(\.players).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for club in large { XCTAssertTrue(club.players.allSatisfy { $0.id / 100 == club.id }) }
        XCTAssertEqual(Career(seed: 902, rules: LeagueRules(activeRoster: 48)).clubs.map(\.players.count), Array(repeating: 48, count: 32))
    }

    func testEditorFieldsCoverAllSixRatings() {
        for position in Position.allCases {
            let fields = PlayerEdit.fields(at: position)
            XCTAssertEqual(Set(fields.map(\.id)), Set(0..<6), position.rawValue)
        }
        XCTAssertEqual(PlayerEdit.fields(at: .qb).first?.label, "Arm strength")
    }

    func testSmallerCustomLeaguePlaysTwoSeasonsWithLegalRosters() throws {
        let rules = LeagueRules(salaryCap: 220_000, activeRoster: 48)
        var career = try Career.firstAppointment(seed: 3_141, rules: rules)
        XCTAssertEqual(career.leagueRules, rules)
        XCTAssertTrue(career.isCustomLeague)
        XCTAssertFalse(career.isStudyEligible)
        try assertLegalRosters(career, limit: 48, cap: 220_000)
        let user = career.openings[0]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        for _ in 0..<2 {
            try playSeasonAndOffseason(&career, user: user)
            try assertLegalRosters(career, limit: 48, cap: 220_000)
        }
    }

    func testLargerCustomLeagueFillsItsRosters() throws {
        let rules = LeagueRules(salaryCap: 300_000, activeRoster: 55)
        var career = try Career.firstAppointment(seed: 2_718, rules: rules)
        try assertLegalRosters(career, limit: 55, cap: 300_000)
        let user = career.openings[2]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        try playSeasonAndOffseason(&career, user: user)
        try assertLegalRosters(career, limit: 55, cap: 300_000)
    }

    func testPlayerEditsReachEveryPlaceAndMarkTheCareer() throws {
        var career = Career(seed: 515)
        let rostered = career.clubs[3].players[0]
        var edit = try XCTUnwrap(career.playerEdit(for: rostered.id))
        // An unchanged edit leaves the career standard.
        try career.applyPlayerEdit(rostered.id, edit)
        XCTAssertFalse(career.isEdited)

        edit.name = "  Sam Editor  "
        edit.age = 29
        edit.skills.speed = 120
        edit.ceiling.speed = 40
        try career.applyPlayerEdit(rostered.id, edit)
        let changed = try XCTUnwrap(career.clubs[3].players.first { $0.id == rostered.id })
        XCTAssertEqual(changed.name, "Sam Editor")
        XCTAssertEqual(changed.age, 29)
        XCTAssertEqual(changed.skills.speed, 99)
        // The ceiling never sits below a current rating.
        XCTAssertEqual(career.hiddenCeiling(of: changed).speed, 99)
        XCTAssertTrue(career.isEdited)
        XCTAssertFalse(career.isStudyEligible)
        XCTAssertEqual(career.editorLog?.entries.count, 1)

        let freeAgent = try XCTUnwrap(career.market?.freeAgents.first)
        var agentEdit = try XCTUnwrap(career.playerEdit(for: freeAgent.id))
        agentEdit.skills.awareness = 88
        try career.applyPlayerEdit(freeAgent.id, agentEdit)
        XCTAssertEqual(career.market?.freeAgents.first { $0.id == freeAgent.id }?.skills.awareness, 88)

        let prospect = try XCTUnwrap(career.draft?.board.first)
        var prospectEdit = try XCTUnwrap(career.playerEdit(for: prospect.id))
        prospectEdit.age = 21
        try career.applyPlayerEdit(prospect.id, prospectEdit)
        XCTAssertEqual(career.draft?.board.first { $0.id == prospect.id }?.athlete.age, 21)
        XCTAssertEqual(career.editorLog?.total, 3)

        prospectEdit.name = " "
        XCTAssertThrowsError(try career.applyPlayerEdit(prospect.id, prospectEdit))
        prospectEdit.name = "Valid Name"
        prospectEdit.age = 60
        XCTAssertThrowsError(try career.applyPlayerEdit(prospect.id, prospectEdit))
        XCTAssertThrowsError(try career.applyPlayerEdit(-5, prospectEdit))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(career)
        let restored = try disk.load(career.id)
        XCTAssertEqual(restored, career)
        XCTAssertTrue(restored.isEdited)
        XCTAssertTrue(try disk.label(for: career.id).hasSuffix(" · Edited"))
    }

    func testStaffAndClubEdits() throws {
        var career = Career(seed: 616)
        let head = try XCTUnwrap(career.staffOffice?.staffs[5].first { $0.role == .head })
        var edit = try XCTUnwrap(career.staffEdit(for: head.id))
        edit.name = "Pat Sideline"
        edit.teaching = 97
        try career.applyStaffEdit(head.id, edit)
        XCTAssertEqual(career.staffOffice?.staffs[5].first { $0.id == head.id }?.teaching, 97)
        XCTAssertEqual(career.offices[5].coach, "Pat Sideline")
        edit.evaluation = 10
        XCTAssertThrowsError(try career.applyStaffEdit(head.id, edit))

        if let candidate = career.staffOffice?.candidates.first {
            var other = try XCTUnwrap(career.staffEdit(for: candidate.id))
            other.specialty = .k
            try career.applyStaffEdit(candidate.id, other)
            XCTAssertEqual(career.staffOffice?.candidates.first { $0.id == candidate.id }?.specialty, .k)
        }

        try career.renameClub(9, to: "River City Pilots")
        XCTAssertEqual(career.clubs[9].name, "River City Pilots")
        XCTAssertThrowsError(try career.renameClub(9, to: String(repeating: "x", count: 41)))
        XCTAssertThrowsError(try career.renameClub(40, to: "Nowhere"))
        XCTAssertTrue(career.isEdited)
        XCTAssertEqual(career.editorLog?.entries.last?.summary, "Cypress City Kings renamed River City Pilots")
    }
}
