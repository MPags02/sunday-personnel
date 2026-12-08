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
}
