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
        XCTAssertTrue(try disk.label(for: career.id).contains("Week 2"))
        let alternate = Career(seed: 98)
        try disk.save(alternate)
        XCTAssertEqual(Set(try disk.ids()), [career.id, alternate.id])
        let current = dir.appendingPathComponent(career.id.uuidString).appendingPathExtension("career")
        try Data([0]).write(to: current)
        XCTAssertEqual(try disk.load(career.id), previous)
        XCTAssertTrue(try disk.label(for: career.id).contains("Week 1"))
        try disk.save(previous)
        var a = try disk.load(career.id), b = previous
        try a.advanceWeek()
        try b.advanceWeek()
        XCTAssertEqual(a, b)
    }

    func testOlderJSONCareerOpensAndMigratesOnNextSave() throws {
        struct LegacyEnvelope: Encodable {
            let version: Int
            let career: Career
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        var original = Career(seed: UInt64.max)
        try original.acceptJob(original.openings[0])
        let market = try XCTUnwrap(original.market)
        let encodedMarket = try JSONEncoder().encode(market)
        var priorMarket = try XCTUnwrap(JSONSerialization.jsonObject(with: encodedMarket) as? [String: Any])
        priorMarket["cap"] = 265_200  // The former 4% rule after one season.
        original.market = try JSONDecoder().decode(LeagueMarket.self, from: JSONSerialization.data(withJSONObject: priorMarket))
        original.random = RandomSource(seed: UInt64.max)
        let file = dir.appendingPathComponent(original.id.uuidString).appendingPathExtension("career")
        let legacy = try JSONEncoder().encode(LegacyEnvelope(version: 1, career: original))
        try legacy.write(to: file)
        var restored = try disk.load(original.id)
        XCTAssertEqual(restored, original)
        try restored.advanceWeek()
        try disk.save(restored)
        XCTAssertTrue(try Data(contentsOf: file).starts(with: Data("bplist00".utf8)))
        XCTAssertEqual(try disk.load(original.id), restored)
        try Data([0]).write(to: file)
        XCTAssertEqual(try disk.load(original.id), original)
        for _ in restored.week...22 { try restored.advanceWeek() }
        try restored.openRetention()
        XCTAssertEqual(restored.market?.cap, 265_200)
        try disk.save(restored)
        XCTAssertEqual(try disk.load(original.id).market?.cap, 265_200)
    }
}
