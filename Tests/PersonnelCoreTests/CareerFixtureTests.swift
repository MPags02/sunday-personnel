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
        #if canImport(Darwin)
        return try (Data(contentsOf: file) as NSData).decompressed(using: .lzma) as Data
        #else
        return try Self.unxz(file)
        #endif
    }

    #if !canImport(Darwin)
    /// Apple's `.lzma` compression writes the xz container, which Foundation can only read on Apple platforms.
    /// Elsewhere the fixtures are unpacked with the `xz` tool, and the tests are skipped when it is missing.
    private static let xz: URL? = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")
        .split(separator: ":").map { URL(fileURLWithPath: String($0)).appendingPathComponent("xz") }
        .first { FileManager.default.isExecutableFile(atPath: $0.path) }

    override func setUpWithError() throws {
        if Self.xz == nil { throw XCTSkip("Reading the career fixtures off Apple platforms needs the xz tool on PATH.") }
    }

    private static func unxz(_ file: URL) throws -> Data {
        let process = Process()
        process.executableURL = try XCTUnwrap(xz)
        process.arguments = ["-dc", file.path]
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: file.path])
        }
        return data
    }
    #endif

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
        XCTAssertEqual(names, ["camp-731", "draft-731", "injury-26901", "retention-731", "review-731", "week1-111428",
                               "week1-31", "week1-650", "week1-72431", "week1-918", "week1-918-first", "week2-918",
                               "week2-918-first"])
        var ids = Set<UUID>()
        for name in names {
            let career = try open(name)
            XCTAssertTrue(ids.insert(career.id).inserted, "\(name) shares a career ID.")
            // Fixtures follow standard, unedited leagues (#279).
            XCTAssertTrue(career.isStudyEligible, "\(name) is a custom or edited league.")
        }
    }

    func testWeekOneFixturesAreFreshHires() throws {
        for name in ["week1-31", "week1-650", "week1-918", "week1-918-first", "week1-72431", "week1-111428"] {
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

    func testOffseasonFixturesFollowOneCareer() throws {
        let review = try open("review-731"), retention = try open("retention-731")
        let draft = try open("draft-731"), camp = try open("camp-731")
        XCTAssertEqual(retention.market?.phase, .retention)
        XCTAssertNotNil(retention.userClub)
        XCTAssertEqual(retention.history, review.history)
        XCTAssertEqual(draft.market?.phase, .freeAgency)
        XCTAssertNotNil(draft.market?.lastBiddingRound, "Bidding round 1 has resolved.")
        XCTAssertEqual(camp.market?.phase, .camp)
        XCTAssertEqual(camp.campGamesPlayed ?? 0, 0)
        let club = try XCTUnwrap(camp.userClub)
        XCTAssertTrue(camp.draft?.selected.contains { $0.teamID == club } == true, "The club drafted at least one player.")
        XCTAssertNotNil(try camp.campProjection(for: club).players.first { $0.previousWork != nil })
    }

    func testHireFixturesShareOneClubAndWeekTwoPromotedTheBackup() throws {
        let hired = try open("week1-918-first"), played = try open("week2-918-first")
        let club = try XCTUnwrap(hired.userClub)
        XCTAssertEqual(played.userClub, club)
        XCTAssertEqual(played.week, 2)
        XCTAssertEqual(played.clubs[club].depth(at: .qb).first?.id, hired.clubs[club].depth(at: .qb)[1].id)
        let game = try XCTUnwrap(played.latestGame)
        XCTAssertTrue(game.events.contains { $0.passerID != nil }, "The week 1 game has passing plays.")
    }
}
