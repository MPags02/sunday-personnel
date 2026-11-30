import XCTest
@testable import PersonnelCore

final class SeasonInstructionTests: XCTestCase {
    func testAnAppointmentAfterTheFinalDoesNotRewriteTheSeason() throws {
        var season = Career(seed: 38370)
        let club = try XCTUnwrap(season.openings.last)
        try season.acceptJob(club)
        season.staffOffice?.budgets[club] = 40_000
        while !season.seasonEnded { try season.advanceWeek() }
        let outgoing = try XCTUnwrap(season.staffMember(.development, club: club))
        let candidates = try XCTUnwrap(season.staffOffice?.candidates)
        let teacher = try XCTUnwrap(candidates.first { $0.role == .development && $0.teaching != outgoing.teaching })

        var held = season, appointed = season
        try appointed.hire(teacher.id, for: .development)
        XCTAssertEqual(held.random, appointed.random)
        try held.openRetention()
        try appointed.openRetention()
        XCTAssertEqual(appointed.clubs[club].players, held.clubs[club].players)
        for athlete in held.clubs[club].players {
            let file = try XCTUnwrap(held.priorSeasons(athlete.id).last?.development)
            XCTAssertEqual(file, appointed.priorSeasons(athlete.id).last?.development)
            XCTAssertEqual(file.coach, outgoing.name)
        }
        XCTAssertEqual(appointed.staffMember(.development, club: club)?.id, teacher.id)
    }

    func testTrainingFollowsActivePracticeAndInjuredPlayersAcrossRealStaffAndClubChanges() throws {
        let season = Career(seed: 12), home = season.clubs[0], rival = season.clubs[1]
        let first = try XCTUnwrap(season.staffMember(.development, club: 0))
        let second = try XCTUnwrap(season.staffMember(.development, club: 1))
        let vertical = ClubInstruction(club: 0, coach: first, plan: .init(offense: .spread, defense: .press))
        let quick = ClubInstruction(club: 1, coach: second, plan: .init(offense: .quick, defense: .quarters))
        let quarterback = try XCTUnwrap(home.depth(at: .qb).first)
        let receiver = try XCTUnwrap(home.depth(at: .wr).first)
        let reserve = try XCTUnwrap(rival.depth(at: .rb).first)
        var record = SeasonInstruction(year: season.year)
        for _ in 1...6 { record.record(vertical, active: [quarterback], practice: [receiver], injured: []) }
        for _ in 1...12 { record.record(quick, active: [quarterback], practice: [], injured: [reserve]) }
        let exposure = try XCTUnwrap(record.instruction(for: quarterback.id))
        XCTAssertEqual(exposure.terms.map(\.weeks), [6, 12])
        XCTAssertEqual(exposure.reportingStaff(at: 1).name, second.name)
        XCTAssertEqual(exposure.average { Double($0.teaching ?? 65) },
                       Double(first.teaching + 2 * second.teaching) / 3, accuracy: 1e-10)
        XCTAssertTrue(exposure.sample(at: 1, position: .qb)?.contains("Other club · 6 weeks") == true)
        XCTAssertFalse(exposure.sample(at: 1, position: .qb)?.contains(first.name) == true)
        XCTAssertEqual(record.instruction(for: receiver.id)?.terms.first?.weeks, 6)
        XCTAssertEqual(record.instruction(for: reserve.id)?.terms.first?.weeks, 12)
        let bytes = try PropertyListEncoder().encode(record)
        XCTAssertEqual(try PropertyListDecoder().decode(SeasonInstruction.self, from: bytes), record)
    }

    func testLegacyWeeksWithAnUndatedStaffChangeRemainUnverified() throws {
        var career = Career(seed: 11)
        let club = career.openings[0]
        try career.acceptJob(club)
        let passer = try XCTUnwrap(career.clubs[club].depth(at: .qb).first)
        let caller = try XCTUnwrap(career.staffMember(.offense, club: club))
        career.week = 19
        career.staffOffice?.record(caller, at: club, from: nil, year: career.year)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(career)
        let restored = try disk.load(career.id)
        let record = try XCTUnwrap(restored.seasonInstruction?.instruction(for: passer.id))
        XCTAssertEqual(record.earlierWeeks, 18)
        XCTAssertNil(record.reportingStaff(at: club).plan)
        XCTAssertEqual(record.reportingStaff(at: club).name, career.staffMember(.development, club: club)?.name)
        XCTAssertNil(record.sample(at: club, position: .qb))
    }
}
