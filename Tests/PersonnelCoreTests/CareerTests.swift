import XCTest
@testable import PersonnelCore

final class CareerTests: XCTestCase {
    func testHiringThroughChampionship() throws {
        var career = Career(seed: 482)
        XCTAssertEqual(career.openings.count, 3)
        XCTAssertThrowsError(try career.advanceWeek())
        try career.acceptJob(career.openings[1])
        XCTAssertThrowsError(try career.acceptJob(1))
        let team = try XCTUnwrap(career.userClub)
        for _ in 1...22 { try career.advanceWeek() }
        XCTAssertTrue(career.seasonEnded)
        XCTAssertEqual(career.history.count, 1)
        XCTAssertEqual(career.schedule.filter(\.played).count, 285)
        XCTAssertEqual(career.schedule.filter { $0.week == 19 }.count, 6)
        XCTAssertEqual(career.schedule.filter { $0.week == 20 }.count, 4)
        XCTAssertNotNil(career.latestGame)
        XCTAssertTrue(career.latestGame?.homeID == team || career.latestGame?.awayID == team)
        XCTAssertEqual(career.history.first?.champion, career.schedule.last?.winner)
        for club in career.history[0].standings { XCTAssertEqual(club.wins + club.losses + club.ties, 17) }
    }

    func testSaveResumeAndRecovery() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        var career = Career(seed: 99)
        try career.acceptJob(career.openings[0])
        try disk.save(career)
        let previous = career
        try career.advanceWeek()
        try disk.save(career)
        XCTAssertEqual(try disk.load(career.id), career)
        let alternate = Career(seed: 98)
        try disk.save(alternate)
        XCTAssertEqual(Set(try disk.ids()), [career.id, alternate.id])
        let current = dir.appendingPathComponent(career.id.uuidString).appendingPathExtension("career")
        try Data([0]).write(to: current)
        XCTAssertEqual(try disk.load(career.id), previous)
        try disk.save(previous)
        var a = try disk.load(career.id), b = previous
        try a.advanceWeek()
        try b.advanceWeek()
        XCTAssertEqual(a, b)
    }
}
