import XCTest
@testable import PersonnelCore

final class SaveSafetyTests: XCTestCase {
    private func savedTwice(seed: UInt64) throws -> (disk: CareerDisk, dir: URL, first: Career, second: Career) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let disk = CareerDisk(directory: dir)
        var game = Career(seed: seed)
        try game.acceptJob(game.openings[0])
        try disk.save(game)
        let first = game
        try game.advanceWeek()
        try disk.save(game)
        return (disk, dir, first, game)
    }

    private func file(_ dir: URL, _ id: UUID, _ suffix: String) -> URL {
        dir.appendingPathComponent(id.uuidString).appendingPathExtension(suffix)
    }

    func testAPartlyWrittenSaveOpensTheBackupWithANotice() throws {
        let (disk, dir, first, second) = try savedTwice(seed: 450)
        defer { try? FileManager.default.removeItem(at: dir) }
        let primary = file(dir, second.id, "career")
        let whole = try Data(contentsOf: primary)
        try whole.prefix(whole.count / 2).write(to: primary)
        let resumed = try disk.resume(second.id)
        XCTAssertEqual(resumed.career, first)
        XCTAssertNotNil(resumed.notice)
    }

    func testBothCopiesDamagedGiveAPlainErrorAndCanBeSetAsideWithoutLosingFiles() throws {
        let (disk, dir, _, game) = try savedTwice(seed: 451)
        defer { try? FileManager.default.removeItem(at: dir) }
        let other = Career(seed: 452)
        try disk.save(other)
        var damaged: [String: Data] = [:]
        for suffix in ["career", "backup"] {
            var bytes = try Data(contentsOf: file(dir, game.id, suffix))
            bytes.replaceSubrange(0..<16, with: Array(repeating: UInt8(0), count: 16))
            try bytes.write(to: file(dir, game.id, suffix))
            damaged[suffix] = bytes
        }
        XCTAssertThrowsError(try disk.resume(game.id)) { XCTAssertEqual($0 as? CareerDisk.SaveError, .damaged) }
        XCTAssertThrowsError(try CareerDisk(directory: dir).load(game.id)) {
            XCTAssertTrue($0.localizedDescription.contains("both damaged"))
        }
        XCTAssertEqual(Set(try disk.ids()), [game.id, other.id])
        // Saving over a damaged pair still refuses to make either damaged file the backup.
        XCTAssertNoThrow(try disk.save(game))
        XCTAssertEqual(try Data(contentsOf: file(dir, game.id, "backup")), damaged["backup"])
        XCTAssertEqual(try disk.load(game.id), game)

        try damaged["career"]!.write(to: file(dir, game.id, "career"))
        let aside = dir.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: aside) }
        let folder = try disk.setAside(game.id, in: aside)
        XCTAssertEqual(try disk.ids(), [other.id])
        for suffix in ["career", "backup"] {
            XCTAssertEqual(try Data(contentsOf: file(folder, game.id, suffix)), damaged[suffix])
            XCTAssertFalse(FileManager.default.fileExists(atPath: file(dir, game.id, suffix).path))
        }
        XCTAssertEqual(try disk.load(other.id), other)

        // A second set-aside of the same career never overwrites the first.
        try disk.save(game)
        XCTAssertNotEqual(try disk.setAside(game.id, in: aside), folder)
        XCTAssertEqual(try Data(contentsOf: file(folder, game.id, "career")), damaged["career"])
    }

    func testAnExportedCopyCanReplaceACareerWhoseFilesAreBothDamaged() throws {
        let (disk, dir, _, game) = try savedTwice(seed: 453)
        defer { try? FileManager.default.removeItem(at: dir) }
        let exported = try disk.export(game.id).data
        for suffix in ["career", "backup"] { try Data([0, 1, 2]).write(to: file(dir, game.id, suffix)) }
        let incoming = try disk.previewImport(exported)
        XCTAssertFalse(incoming.matchesLocal)
        XCTAssertEqual(try disk.install(incoming, replacing: incoming.replacesLocal), game)
        XCTAssertEqual(try disk.resume(game.id).career, game)
        XCTAssertNil(try disk.resume(game.id).notice)
    }

    func testPackedImportPreservesTheBackupAndRecoversBothDamagedCopies() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        var game = Career(seed: 454)
        let club = game.openings[0]
        try game.acceptJob(club)
        var draw = RandomSource(seed: 454)
        let retired = RosterFactory.athlete(id: 880_450, position: .wr, age: 39, level: 65, random: &draw)
        let report = InjuryRecord(year: game.year - 2, week: 5, club: club, expectedWeeks: 3, preseason: false,
                                  followUp: .init(position: .wr, otherStarters: nil, adjustment: 0, clearance: "Week 8"))
        game.retirees = (game.retirees ?? []) + [.init(athlete: retired, clubID: club, year: game.year - 1)]
        game.injuriesByPlayer = [retired.id: [report]]
        game.historyArchive.active = game.historyArchive.active ?? [:]

        let primary = file(dir, game.id, "career")
        let backup = file(dir, game.id, "backup")
        try disk.save(game)
        let first = try Data(contentsOf: primary)
        game.week += 1
        try disk.save(game)
        let current = try disk.export(game.id).data
        let envelope = try XCTUnwrap(PropertyListSerialization.propertyList(from: current, format: nil) as? [String: Any])
        XCTAssertEqual(envelope["version"] as? Int, 8)
        XCTAssertNotEqual(first, current)

        let unchanged = try disk.previewImport(current)
        XCTAssertTrue(unchanged.matchesLocal)
        _ = try disk.install(unchanged)
        XCTAssertEqual(try Data(contentsOf: backup), first)

        let damaged = Data([0, 1, 2])
        try damaged.write(to: primary)
        let fromBackup = try disk.previewImport(current)
        XCTAssertTrue(fromBackup.replacesLocal)
        _ = try disk.install(fromBackup, replacing: true)
        XCTAssertEqual(try Data(contentsOf: primary), current)
        XCTAssertEqual(try Data(contentsOf: backup), first)

        try damaged.write(to: primary)
        try damaged.write(to: backup)
        let recovery = try disk.previewImport(current)
        XCTAssertFalse(recovery.replacesLocal)
        _ = try disk.install(recovery)
        XCTAssertEqual(try Data(contentsOf: primary), current)
        XCTAssertEqual(try Data(contentsOf: backup), damaged)

        let resumed = try CareerDisk(directory: dir).resume(game.id)
        XCTAssertNil(resumed.notice)
        XCTAssertEqual(resumed.career.week, game.week)
        XCTAssertEqual(try resumed.career.medicalArchive.filed[retired.id]?.read(), [report])
    }

    func testARemovedCareerIsMissingRatherThanDamaged() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = CareerDisk(directory: dir)
        XCTAssertThrowsError(try disk.resume(UUID())) { XCTAssertNil($0 as? CareerDisk.SaveError) }
    }

    func testOutOfSpaceIsRecognizedThroughUnderlyingErrors() {
        XCTAssertTrue(CareerDisk.SaveError.isOutOfSpace(CocoaError(.fileWriteOutOfSpace)))
        let posix = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        XCTAssertTrue(CareerDisk.SaveError.isOutOfSpace(posix))
        let wrapped = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError, userInfo: [NSUnderlyingErrorKey: posix])
        XCTAssertTrue(CareerDisk.SaveError.isOutOfSpace(wrapped))
        XCTAssertFalse(CareerDisk.SaveError.isOutOfSpace(CocoaError(.fileWriteNoPermission)))
        XCTAssertTrue(CareerDisk.SaveError.outOfSpace.localizedDescription.contains("safe at its last save"))
    }
}
