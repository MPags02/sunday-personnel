import XCTest
@testable import PersonnelCore

/// The iPhone UI tests open these frozen careers through the player's import path. Each one must still load
/// like a real save and stay at the state its tests rely on. Rebuild them with Tools/CareerFixtures/generate.sh.
final class CareerFixtureTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("UITests/Fixtures", isDirectory: true)

    private static var opened: [String: Career] = [:]

    private func packed(_ name: String) throws -> Data {
        let file = Self.folder.appendingPathComponent("\(name).career.lzma")
        return try (Data(contentsOf: file) as NSData).decompressed(using: .lzma) as Data
    }

    /// Opens a fixture the way the app's launch hook does. Each one is decoded once per test run.
    private func open(_ name: String) throws -> Career {
        if let career = Self.opened[name] { return career }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        let incoming = try disk.previewImport(try packed(name))
        XCTAssertEqual(incoming.action, "Import and open", name)
        let installed = try disk.install(incoming, replacing: true)
        let career = try disk.resume(installed.id).career
        XCTAssertEqual(career, installed, name)
        Self.opened[name] = career
        return career
    }

    func testRelaunchReplacesTheCopyAnEarlierTestChanged() throws {
        let data = try packed("week2-918")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        let installed = try disk.install(try disk.previewImport(data), replacing: true)
        var changed = installed
        changed.calendarNotice = "Changed by an earlier test"
        try disk.save(changed)
        let restored = try disk.install(try disk.previewImport(data), replacing: true)
        XCTAssertEqual(try disk.resume(restored.id).career, installed)
        XCTAssertEqual(try disk.ids(), [installed.id])
    }

    func testEveryCommittedFixtureHasARecipeAndLoads() throws {
        let names = try FileManager.default.contentsOfDirectory(atPath: Self.folder.path)
            .filter { $0.hasSuffix(".career.lzma") }.map { String($0.dropLast(".career.lzma".count)) }.sorted()
        XCTAssertEqual(names, ["injury-26901", "review-731", "week1-111428", "week1-31", "week1-650", "week1-72431",
                               "week1-918", "week2-918"])
        var ids = Set<UUID>()
        for name in names { XCTAssertTrue(ids.insert(try open(name).id).inserted, "\(name) shares a career ID.") }
    }

    func testWeekOneFixturesAreFreshHires() throws {
        for name in ["week1-31", "week1-650", "week1-918", "week1-72431", "week1-111428"] {
            let career = try open(name)
            let club = try XCTUnwrap(career.userClub, name)
            XCTAssertEqual(career.week, 1, name)
            XCTAssertEqual(career.market?.phase, .season, name)
            XCTAssertNil(career.previousClubGame(club), name)
        }
        let broadcast = try open("week1-72431")
        XCTAssertTrue(broadcast.schedule.contains { $0.week == 1 && $0.includes(broadcast.userClub!) }, "Watch this game needs a fixture.")
        let returns = try open("week1-111428")
        XCTAssertGreaterThanOrEqual(returns.returnDepthCandidates(.kickoff, for: returns.userClub!).count, 2)
    }

    func testMidSeasonAndReviewFixtures() throws {
        let waiver = try open("week2-918")
        XCTAssertEqual(waiver.week, 2)
        XCTAssertEqual(waiver.market?.phase, .season)
        let injury = try open("injury-26901")
        XCTAssertNotNil(injury.weeklyStarterInjuries(for: try XCTUnwrap(injury.userClub)))
        XCTAssertLessThanOrEqual(injury.week, 18)
        let review = try open("review-731")
        XCTAssertTrue(review.seasonEnded)
        XCTAssertEqual(review.market?.phase, .review)
        XCTAssertNotNil(review.userClub)
    }
}
