import XCTest
@testable import PersonnelCore

final class PassingProjectionTests: XCTestCase {
    func testReadingFilesIsRepeatableAndSpendsNoVisitsOrSimulationDraws() throws {
        var career = Career(seed: 12131)
        let club = career.openings[0]
        try career.acceptJob(club)
        let original = career
        let qb = try XCTUnwrap(career.draft?.board.first { $0.athlete.position == .qb })
        let room = career.passingEnvironment(for: club)
        XCTAssertEqual(room.opponents.count, 3)
        XCTAssertGreaterThan(room.callCount, 30)
        let first = try XCTUnwrap(room.projection(for: qb))
        XCTAssertTrue(first.scouting.contains("broad estimate"))
        XCTAssertLessThan(first.lowYards, first.highYards)
        XCTAssertGreaterThan(first.secondTargetRate, 0)
        XCTAssertGreaterThan(first.latePressureRate, 0)
        XCTAssertGreaterThan(first.scrambleRate, 0)
        XCTAssertGreaterThan(try XCTUnwrap(first.yardsPerScramble), 0)
        XCTAssertEqual(first.readings.count, PassingProjection.measures.count)
        let index = try XCTUnwrap(PassingProjection.measures.firstIndex { $0.hasPrefix("Scrambles /") })
        XCTAssertEqual(first.readings[index], String(format: "%.1f / %.1f", first.scrambleRate, try XCTUnwrap(first.yardsPerScramble)))
        XCTAssertLessThan(first.latePressureRate, first.insidePressureRate + first.edgePressureRate)
        XCTAssertEqual(first, career.passingEnvironment(for: club).projection(for: qb))
        XCTAssertEqual(career, original)
        XCTAssertNil(room.projection(for: try XCTUnwrap(career.draft?.board.first { $0.athlete.position != .qb })))
        let role = PlayerRole.preferred(at: .qb, in: career.clubs[club].plan)
        try career.scout(qb.id, method: .film, roleName: role.name)
        try career.scout(qb.id, method: .workout)
        try career.scout(qb.id, method: .interview)
        let updated = try XCTUnwrap(career.draft?.board.first { $0.id == qb.id })
        let filed = try XCTUnwrap(room.projection(for: updated))
        XCTAssertTrue(filed.scouting.contains("all four"))
        XCTAssertNotEqual(first, filed)
        XCTAssertEqual(room.startingProjection()?.name, career.clubs[club].depth(at: .qb).first?.name)
    }

    func testReadingsShowOneScoutingValueAndIdentifyUnavailableScrambleYards() throws {
        let measures = PassingProjection.measures
        let range = try XCTUnwrap(measures.firstIndex(of: "Skill scenarios · net yards"))
        let scrambles = try XCTUnwrap(measures.firstIndex(of: "Scrambles / 100 dropbacks · yards per scramble"))
        for (high, expected) in [(7.12, "7.1"), (7.14, "7.1"), (8.21, "7.1–8.2")] {
            let projection = PassingProjection(name: "Quarterback", scouting: "Staff practice estimate", netYards: 7.12,
                deepRate: 25, sackRate: 6, pickRate: 2, scrambleRate: 0, yardsPerScramble: nil,
                lowYards: 7.12, highYards: high, insidePressureRate: 12, edgePressureRate: 21,
                secondTargetRate: 13, latePressureRate: 7)
            XCTAssertEqual(projection.readings[range], expected)
            XCTAssertEqual(projection.readings[scrambles], "0.0 / n/a")
        }
    }

    func testHealthyProtectionAndVacanciesAffectTheReport() throws {
        var career = Career(seed: 17551)
        let club = career.openings[0], file = try XCTUnwrap(career.draft?.board.first { $0.athlete.position == .qb })
        func sacks(with grade: Double) throws -> Double {
            for i in career.clubs[club].players.indices where [.ot,.og,.c].contains(career.clubs[club].players[i].position) {
                career.clubs[club].players[i].skills.technique = grade
                career.clubs[club].players[i].skills.power = grade
                career.clubs[club].players[i].skills.awareness = grade
            }
            return try XCTUnwrap(career.passingEnvironment(for: club).projection(for: file)).sackRate
        }
        let weak = try sacks(with: 35), strong = try sacks(with: 94)
        XCTAssertGreaterThan(weak, strong)
        career.clubs[club].players.removeAll { $0.position == .qb }
        let room = career.passingEnvironment(for: club)
        XCTAssertNil(room.startingProjection())
        XCTAssertNotNil(room.projection(for: file))
        career.clubs[club].players.removeAll { $0.position == .c }
        let vacancy = career.passingEnvironment(for: club)
        XCTAssertTrue(vacancy.notes.contains { $0.contains("1 C") })
        XCTAssertNil(vacancy.projection(for: file))
    }

    func testArchivedTackleFilmOnlyCreditsHisWorkForThisClub() throws {
        var career = Career(seed: 12131)
        let club = career.openings[0], tackles = career.clubs[club].depth(at: .ot)
        var film = FilmCounts()
        film.passBlocks = 59
        film.pressuresAllowed = 7
        var line = PlayerLine()
        line.film = film
        let prior = PlayerSeason(year: 2025, club: club, line: line)
        let traded = PlayerSeason(year: 2025, club: (club + 1) % 32, line: line)
        career.playerHistory = [tackles[0].id: [prior], tackles[1].id: [traded]]
        XCTAssertTrue(career.passingEnvironment(for: club).notes.contains { $0.contains("2025 club film · pressure allowed on 7 of 59") })
        career.teamStatistics = [club: [tackles[1].id: line]]
        XCTAssertTrue(career.passingEnvironment(for: club).notes.contains { $0.contains("2026 club film · pressure allowed on 7 of 59") })
    }
}
