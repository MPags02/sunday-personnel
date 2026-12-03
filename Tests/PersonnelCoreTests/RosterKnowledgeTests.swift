import XCTest
@testable import PersonnelCore

/// #239: a club knows a player's true ratings the instant he joins, and keeps knowing its own offseason free-agent
/// departures until the next season starts. Every other club keeps its scouting read.
final class RosterKnowledgeTests: XCTestCase {
    /// A free agent no club had last season and whom the club's scouts read as a range.
    private func stranger(_ game: Career, club: Int) throws -> Athlete {
        try XCTUnwrap(game.market?.freeAgents.first { player in
            game.clubs.indices.allSatisfy { !game.wasOnRosterLastSeason(player.id, club: $0) }
                && game.proScoutingReport(for: player, observer: club).low < game.proScoutingReport(for: player, observer: club).high
                && game.staffGrade(of: player, for: club) != player.grade
        })
    }

    private func career() throws -> (Career, Int, Int) {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        return (game, club, (club + 1) % game.clubs.count)
    }

    func testAPlayerIsKnownTheInstantHeJoinsTheRoster() throws {
        var (game, club, rival) = try career()
        let player = try stranger(game, club: club)
        XCTAssertNil(game.rosterKnowledge(of: player.id, club: club))
        game.market?.freeAgents.removeAll { $0.id == player.id }
        game.clubs[club].players.append(player)
        let report = game.proScoutingReport(for: player, observer: club)
        XCTAssertEqual(game.rosterKnowledge(of: player.id, club: club), .current)
        XCTAssertEqual(report.assessment, player.grade)
        XCTAssertEqual(report.range, String(player.grade))
        XCTAssertEqual(report.gradeLabel, "Known OVR")
        XCTAssertTrue(report.film.hasPrefix("On your roster ·") || report.film == "On your roster")
        XCTAssertFalse(report.film.contains("last season"))
        XCTAssertEqual(game.staffSkills(of: player, for: club), player.skills, "the club's decisions use his true skills")
        XCTAssertEqual(game.staffGrade(of: player, for: club), player.grade)
        XCTAssertNil(game.rosterKnowledge(of: player.id, club: rival), "another club keeps its read")
        XCTAssertNotEqual(game.proScoutingReport(for: player, observer: rival).low, game.proScoutingReport(for: player, observer: rival).high)
    }

    func testPracticeSquadAndInjuredReserveCountAsTheRoster() throws {
        var (game, club, _) = try career()
        let player = try stranger(game, club: club)
        game.market?.freeAgents.removeAll { $0.id == player.id }
        if game.market?.reserves == nil { game.market?.reserves = ReserveLists() }
        game.market?.reserves?.practice[club, default: []].append(player)
        XCTAssertEqual(game.rosterKnowledge(of: player.id, club: club), .current)
        game.market?.reserves?.practice[club] = []
        game.market?.reserves?.injured[club, default: []].append(player)
        XCTAssertEqual(game.rosterKnowledge(of: player.id, club: club), .current)
    }

    func testAnOffseasonDepartureStaysKnownUntilTheNextSeasonStarts() throws {
        var (game, club, rival) = try career()
        let player = try stranger(game, club: club)
        game.market?.freeAgents.removeAll { $0.id == player.id }
        game.clubs[club].players.append(player)
        game.market?.contracts[player.id] = try Deal(annual: 900, years: 1, guaranteed: 0, shape: .even)
        game.market?.phase = .camp
        game.market?.newsYear = game.year + 1
        try game.release(player.id, from: club)
        XCTAssertTrue(game.market?.freeAgents.contains { $0.id == player.id } == true)
        XCTAssertEqual(game.rosterKnowledge(of: player.id, club: club), .departed)
        let report = game.proScoutingReport(for: player, observer: club)
        XCTAssertEqual(report.range, String(player.grade))
        XCTAssertTrue(report.film.hasPrefix("Left your roster this offseason"))
        XCTAssertNil(game.rosterKnowledge(of: player.id, club: rival))

        // The next season starts: he is a free agent the club only reads again.
        game.year += 1
        game.week = 1
        game.market?.phase = .season
        game.market?.newsYear = game.year
        XCTAssertNil(game.rosterKnowledge(of: player.id, club: club))
    }

    func testAPlayerReleasedInSeasonIsReadAgainOnceHeLeaves() throws {
        var (game, club, _) = try career()
        let player = try stranger(game, club: club)
        game.market?.freeAgents.removeAll { $0.id == player.id }
        game.clubs[club].players.append(player)
        game.market?.contracts[player.id] = try Deal(annual: 900, years: 1, guaranteed: 0, shape: .even)
        XCTAssertEqual(game.market?.phase, .season)
        try game.release(player.id, from: club)
        XCTAssertNil(game.rosterKnowledge(of: player.id, club: club))
        XCTAssertNil(game.market?.offseasonDepartures)
    }

    func testTheDepartureRecordIsSavedAndAnOlderSaveHasNone() throws {
        var (game, club, _) = try career()
        let player = try stranger(game, club: club)
        game.market?.freeAgents.removeAll { $0.id == player.id }
        game.clubs[club].players.append(player)
        game.market?.contracts[player.id] = try Deal(annual: 900, years: 1, guaranteed: 0, shape: .even)
        game.market?.phase = .camp
        game.market?.newsYear = game.year + 1
        try game.release(player.id, from: club)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(game)
        XCTAssertEqual(try disk.load(game.id).market?.offseasonDepartures, game.market?.offseasonDepartures)

        // Without the record (an older save), the departed player is read again, as before.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(game.market!)) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "offseasonDepartures"))
        var older = game
        older.market = try JSONDecoder().decode(LeagueMarket.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(older.rosterKnowledge(of: player.id, club: club))
    }
}
