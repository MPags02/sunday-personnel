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
        for name in names { XCTAssertTrue(ids.insert(try open(name).id).inserted, "\(name) shares a career ID.") }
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

    /// The League wire (#497) turns every filed move of a real career into a table row. Any sentence the engine
    /// files that the wire cannot place would show here as a note.
    func testTheLeagueWireReadsEveryFiledMoveOfACareerThroughItsOffseason() throws {
        let camp = try open("camp-731")
        let years = try XCTUnwrap(camp.market?.transactionYears)
        var moves: [WireMove] = []
        for year in years { moves += camp.wireMoves(in: year) }
        XCTAssertFalse(moves.isEmpty)
        let filed = years.reduce(0) { total, year in
            total + (camp.market?.transactions(in: year) ?? []).filter { !$0.summary.hasPrefix("Preseason ") }.count
        }
        XCTAssertEqual(moves.count, filed)
        for verb in [" released ", " traded ", " chose ", " selected ", " claimed ", " retained ", " extension with "] {
            XCTAssertEqual(moves.filter { $0.kind == .note && $0.summary.contains(verb) }.map(\.summary), [], verb)
        }
        let kinds = Set(moves.map(\.kind))
        for kind in [WireMoveKind.signed, .released, .drafted] { XCTAssertTrue(kinds.contains(kind), kind.rawValue) }
        for move in moves where move.kind != .note && move.kind != .traded && move.kind != .staff {
            XCTAssertNotNil(move.from ?? move.to, move.summary)
        }
        for move in moves where move.kind == .drafted {
            XCTAssertNotNil(move.pick, move.summary)
            XCTAssertNotNil(move.to, move.summary)
        }
        for move in moves where move.kind == .signed && move.summary.contains(" per year") {
            XCTAssertNotNil(move.annual, move.summary)
            XCTAssertNotNil(move.years, move.summary)
        }
        for move in moves where move.kind == .signed && move.summary.contains(" salary week") {
            XCTAssertNotNil(move.annual, move.summary)
            XCTAssertNotNil(move.weeks, move.summary)
        }
        for move in moves where move.kind == .traded {
            XCTAssertEqual(move.sides.count, 2, move.summary)
            XCTAssertFalse(move.sides.contains { $0.pieces.isEmpty }, move.summary)
            XCTAssertEqual(Set(move.sides.map(\.club)).count, 2, move.summary)
        }
        // Rows are newest first, and each names its player when he is still on file.
        for year in years {
            let rows = camp.wireMoves(in: year)
            XCTAssertEqual(rows.map(\.id), rows.map(\.id).sorted(by: >))
        }
        XCTAssertTrue(moves.contains { $0.player != nil && $0.name != nil && $0.position != nil })

        var legacy = camp
        legacy.honorRolls = nil
        let player = try XCTUnwrap(legacy.retiredCareers().first { $0.seasons > 0 && $0.proBowls == 0 })
        let season = try XCTUnwrap(legacy.priorSeasons(player.player).first { season in
            legacy.history.contains { $0.year == season.year }
        })
        let roll = try XCTUnwrap(legacy.honorRoll(year: season.year))
        let slot = try XCTUnwrap(HonorSlot(rawValue: player.position.rawValue))
        let selection = HonorSelection(player: player.player, name: player.name, slot: slot, club: season.club, score: 1)
        var saved = legacy
        saved.honorRolls = [SeasonHonorRoll(year: roll.year, firstTeam: roll.firstTeam, secondTeam: roll.secondTeam,
                                          proBowl: roll.proBowl + [selection], firstTeamBar: roll.firstTeamBar)]
        XCTAssertEqual(saved.retiredCareers().first { $0.player == player.player }?.proBowls, 1)

        for career in [saved, legacy] {
            let retired = career.retiredCareers()
            let scored = career.honorArchive
            XCTAssertEqual(retired.map(\.player), career.retirementDirectory.map(\.id))
            for line in retired {
                let seasons = career.priorSeasons(line.player)
                let resume = scored.resume(for: line.player, seasons: seasons).resume
                let category = Career.careerCategory(for: line.position)
                let total: Double? = seasons.contains(where: { $0.line.snaps > 0 })
                    ? seasons.reduce(0) { $0 + category.value($1.line) } : nil
                XCTAssertEqual(line.seasons, resume.seasons, line.name)
                XCTAssertEqual(line.proBowls, resume.proBowls, line.name)
                XCTAssertEqual(line.allPros, resume.firstTeam + resume.secondTeam, line.name)
                XCTAssertEqual(line.championships, resume.championships, line.name)
                XCTAssertEqual(line.stat, total, line.name)
                XCTAssertEqual(line.hallOfFame, career.hallOfFameInduction(for: line.player), line.name)
            }
        }
        var checks = 0
        XCTAssertThrowsError(try legacy.retiredCareers(checkingCancellation: {
            checks += 1
            if checks == 5 { throw CancellationError() }
        })) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }
}
