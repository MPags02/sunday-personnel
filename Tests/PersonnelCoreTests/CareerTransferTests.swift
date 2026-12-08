import XCTest
@testable import PersonnelCore

final class CareerTransferTests: XCTestCase {
    func testIdenticalImportBackupStillRequiresConfirmationAndRejectsAChangedBackup() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        var first = Career(seed: 731)
        try first.acceptJob(first.openings[0])
        try disk.save(first)
        let original = try disk.export(first.id).data
        var second = first
        try second.advanceWeek()
        try disk.save(second)
        let latest = try disk.export(first.id).data

        let base = directory.appendingPathComponent(first.id.uuidString)
        let primary = base.appendingPathExtension("career")
        let backup = base.appendingPathExtension("backup")
        let damaged = Data([0, 1, 2])
        try damaged.write(to: primary)

        let pending = try disk.previewImport(original)
        XCTAssertFalse(pending.matchesLocal)
        XCTAssertTrue(pending.replacesLocal)
        XCTAssertEqual(pending.prompt, "Replace local career?")
        XCTAssertThrowsError(try disk.install(pending))
        XCTAssertEqual(try Data(contentsOf: primary), damaged)

        try latest.write(to: backup)
        XCTAssertThrowsError(try disk.install(pending, replacing: true)) {
            XCTAssertTrue($0.localizedDescription.contains("local career changed"))
        }
        XCTAssertEqual(try Data(contentsOf: backup), latest)
        XCTAssertEqual(try Data(contentsOf: primary), damaged)

        try original.write(to: backup)
        XCTAssertEqual(try disk.install(pending, replacing: true), first)
        XCTAssertEqual(try Data(contentsOf: primary), original)
        XCTAssertEqual(try Data(contentsOf: backup), original)
        XCTAssertFalse(try disk.export(first.id).fromBackup)
    }

    func testFirstSaveAfterImportReusesTheValidatedHistoricalVault() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = CareerDisk(directory: root.appendingPathComponent("source"))
        var game = Career(seed: 431)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.playerHistory = [:]
        game.market?.transactionSeasons = [game.year - 1: [
            LeagueTransaction(phase: .season, week: 10, summary: "A completed-season signing.")
        ]]
        try source.save(game)

        func fields(_ bytes: Data) throws -> [String: Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
        }
        func encoded(_ fields: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: fields, format: .binary, options: 0)
        }

        var checkpoint = try fields(source.export(game.id).data)
        var dynasty = try XCTUnwrap(checkpoint["dynasty"] as? [String: Any])
        let payload = try XCTUnwrap(dynasty["vault"] as? Data)
        var historical = try fields(CareerArchivePage(payload, expandedSize: dynasty["expandedVault"] as? Int).read())
        // An ignored field survives only when the original validated bytes are reused.
        historical["checkpointMarker"] = "Original archive"
        let originalVault = try encoded(historical)
        dynasty["vault"] = originalVault
        dynasty.removeValue(forKey: "expandedVault")
        checkpoint["dynasty"] = dynasty
        let incomingData = try encoded(checkpoint)

        for scenario in ["new", "identical", "replacement"] {
            let destination = CareerDisk(directory: root.appendingPathComponent(scenario))
            let primary = destination.directory.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
            let backup = primary.deletingPathExtension().appendingPathExtension("backup")
            if scenario == "identical" {
                try FileManager.default.createDirectory(at: destination.directory, withIntermediateDirectories: true)
                try incomingData.write(to: primary, options: .atomic)
            } else if scenario == "replacement" {
                var earlier = game
                earlier.clubs[club].plan.aggression = 0.25
                try CareerDisk(directory: destination.directory).save(earlier)
            }
            let previous = try? Data(contentsOf: primary)
            let preview = try destination.previewImport(incomingData)
            XCTAssertEqual(preview.matchesLocal, scenario == "identical")
            var installed = try destination.install(preview, replacing: scenario == "replacement")
            if scenario == "replacement" {
                XCTAssertEqual(try Data(contentsOf: backup), previous)
            } else {
                XCTAssertFalse(FileManager.default.fileExists(atPath: backup.path))
            }

            installed.clubs[club].plan.aggression = 0.75
            try destination.save(installed)
            let saved = try fields(Data(contentsOf: primary))
            let savedDynasty = try XCTUnwrap(saved["dynasty"] as? [String: Any])
            XCTAssertEqual(savedDynasty["vault"] as? Data, originalVault, scenario)
            XCTAssertEqual(try Data(contentsOf: backup), incomingData, scenario)
            XCTAssertEqual(try CareerDisk(directory: destination.directory).load(game.id), installed, scenario)
        }
    }

    func testExchangeMaintainsIdentityProgressRecoveryAndConcurrentDecisions() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let home = CareerDisk(directory: root.appendingPathComponent("home"))
        let away = CareerDisk(directory: root.appendingPathComponent("away"))
        var game = Career(seed: 431)
        try game.acceptJob(game.openings[0])
        try game.scout(XCTUnwrap(game.draft?.board.first?.id), method: .film)
        try home.save(game)
        let weekOne = try home.export(game.id)
        let fresh = try away.previewImport(weekOne.data)
        XCTAssertNil(fresh.existingTitle)
        XCTAssertFalse(fresh.matchesLocal)
        XCTAssertEqual(try away.ids(), [])
        XCTAssertEqual(try away.install(fresh), game)
        XCTAssertEqual(try away.export(game.id).data, weekOne.data)
        var second = try away.load(game.id)
        try second.advanceWeek()
        try away.save(second)
        let weekTwo = try away.export(game.id)
        let pending = try home.previewImport(weekTwo.data)
        XCTAssertEqual(pending.existingTitle, weekOne.title)
        XCTAssertEqual(pending.title, weekTwo.title)
        XCTAssertThrowsError(try home.install(pending))
        XCTAssertEqual(try home.export(game.id).data, weekOne.data)
        try game.advanceWeek()
        XCTAssertEqual(game, second)
        try game.advanceWeek()
        try home.save(game)
        XCTAssertThrowsError(try home.install(pending, replacing: true))
        let replacement = try home.previewImport(weekTwo.data)
        let weekThree = try home.export(game.id)
        XCTAssertEqual(try home.install(replacement, replacing: true), second)
        XCTAssertEqual(try home.export(game.id).data, weekTwo.data)
        let base = home.directory.appendingPathComponent(game.id.uuidString)
        XCTAssertEqual(try Data(contentsOf: base.appendingPathExtension("backup")), weekThree.data)
        let identical = try home.previewImport(weekTwo.data)
        XCTAssertTrue(identical.matchesLocal)
        XCTAssertFalse(identical.replacesLocal)
        _ = try home.install(identical)
        var earlier = try XCTUnwrap(PropertyListSerialization.propertyList(from: weekTwo.data, format: nil) as? [String: Any])
        earlier["savedAt"] = Date(timeIntervalSince1970: 1_700_000_000)
        let dated = try home.previewImport(PropertyListSerialization.data(fromPropertyList: earlier, format: .binary, options: 0))
        XCTAssertTrue(dated.replacesLocal)
        XCTAssertTrue(dated.title.hasPrefix(weekTwo.title))
        XCTAssertNotEqual(dated.title, dated.existingTitle)
        XCTAssertEqual(try Data(contentsOf: base.appendingPathExtension("backup")), weekThree.data)

        // Only the validated checkpoint may leave the game, even if the primary was damaged.
        try Data([0]).write(to: base.appendingPathExtension("career"))
        let recovered = try home.export(game.id)
        XCTAssertTrue(recovered.fromBackup)
        XCTAssertEqual(recovered.data, weekThree.data)
        let fix = try home.previewImport(weekTwo.data)
        _ = try home.install(fix, replacing: true)
        XCTAssertEqual(try home.load(game.id), second)
        XCTAssertEqual(try Data(contentsOf: base.appendingPathExtension("backup")), weekThree.data)
        let future = Data(#"{"version":99}"#.utf8)
        XCTAssertThrowsError(try home.previewImport(future))
        XCTAssertThrowsError(try home.previewImport(Data([0])))
        XCTAssertEqual(try home.export(game.id).data, weekTwo.data)
        let pendingBeforeFutureSave = try home.previewImport(weekOne.data)
        try future.write(to: base.appendingPathExtension("career"))
        XCTAssertThrowsError(try home.install(pendingBeforeFutureSave, replacing: true)) {
            XCTAssertTrue($0.localizedDescription.contains("newer version"))
        }
        XCTAssertThrowsError(try home.previewImport(weekOne.data))
        XCTAssertThrowsError(try home.export(game.id))
        XCTAssertEqual(try Data(contentsOf: base.appendingPathExtension("career")), future)
    }

    func testShelfExportChecksTheExactPrimaryAfterClosingTheCareer() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = CareerDisk(directory: directory)
        let shelf = CareerDisk(directory: directory)
        var career = Career(seed: 431)
        try career.acceptJob(career.openings[0])
        try writer.save(career)

        let path = directory.appendingPathComponent(career.id.uuidString).appendingPathExtension("career")
        let oldBytes = try Data(contentsOf: path)
        XCTAssertEqual(try shelf.resume(career.id).career, career)
        shelf.closeSession()
        let old = try shelf.export(career.id)
        XCTAssertEqual(old.data, oldBytes)
        XCTAssertTrue(old.title.hasSuffix("Week 1"))
        XCTAssertFalse(old.fromBackup)

        try career.advanceWeek()
        try writer.save(career)
        let latestBytes = try Data(contentsOf: path)
        let latest = try shelf.export(career.id)
        XCTAssertEqual(latest.data, latestBytes)
        XCTAssertTrue(latest.title.hasSuffix("Week 2"))
        XCTAssertFalse(latest.fromBackup)

        let other = Career(seed: 432)
        try writer.save(other)
        XCTAssertEqual(try shelf.export(other.id).data, try writer.export(other.id).data)
        XCTAssertEqual(try shelf.export(career.id).data, latestBytes)
        // Keep both the size and modification date while changing the validated file content.
        let date = try XCTUnwrap(path.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        var damaged = latestBytes
        damaged[damaged.startIndex] ^= 255
        try damaged.write(to: path)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: path.path)
        let recovered = try shelf.export(career.id)
        XCTAssertEqual(recovered.data, oldBytes)
        XCTAssertEqual(recovered.title, old.title)
        XCTAssertTrue(recovered.fromBackup)
    }
}
