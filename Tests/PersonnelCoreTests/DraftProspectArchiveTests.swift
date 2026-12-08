import XCTest
@testable import PersonnelCore

final class DraftProspectArchiveTests: XCTestCase {
    func testInactiveFilesSurviveMigrationWarmSaveAndRecovery() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var game = Career(seed: 918)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let personnel = game.currentPersonnel()
        var former = try XCTUnwrap(game.draft?.board.first { personnel[$0.id] == nil && game.market?.contracts[$0.id] == nil })
        former.collegeClassYear = game.year - 2
        former.openQuestion = "What did his own staff see?"
        let collegeStats = try XCTUnwrap(former.collegeStats)
        var active = former
        active.athlete = try XCTUnwrap(game.clubs[club].players.first)
        game.draftArchive = [former.id: former, active.id: active]
        game.playerHistory = [:]

        let primary = directory.appendingPathComponent(game.id.uuidString + ".career")
        let backup = directory.appendingPathComponent(game.id.uuidString + ".backup")
        let disk = CareerDisk(directory: directory)
        let decoder = PropertyListDecoder()
        func document(_ data: Data) throws -> [String: Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        }
        func binary(_ value: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
        }

        try disk.save(game)
        var envelope = try document(Data(contentsOf: primary))
        XCTAssertEqual(envelope["version"] as? Int, 11)
        var dynasty = try XCTUnwrap(envelope["dynasty"] as? [String: Any])
        let encodedVault = try XCTUnwrap(dynasty["vault"] as? Data)
        let expanded = try CareerArchivePage(encodedVault, expandedSize: dynasty["expandedVault"] as? Int).read()
        var vault = try decoder.decode(CareerDisk.SeasonVault.self, from: expanded)
        XCTAssertEqual(vault.draftClasses[active.id], active)
        XCTAssertNil(vault.draftClasses[former.id])
        XCTAssertEqual(try vault.filedDraftClasses?[former.id]?.read(player: former.id), former)

        // Recreate a pre-filing save with the original typed draft archive.
        vault.filedDraftClasses = nil
        vault.draftClasses[former.id] = former
        var legacyDynasty = dynasty
        legacyDynasty["vault"] = try PropertyListEncoder().encode(vault)
        legacyDynasty["expandedVault"] = nil
        let compressed = (dynasty["expandedPages"] as? [String: Int])?.isEmpty == false
        var legacyEnvelope = envelope
        legacyEnvelope["version"] = compressed ? 5 : 3
        legacyEnvelope["dynasty"] = legacyDynasty
        let legacy = try binary(legacyEnvelope)
        try legacy.write(to: primary)

        let migration = CareerDisk(directory: directory)
        let original = try migration.load(game.id)
        XCTAssertEqual(original.draftArchive, game.draftArchive)
        try migration.save(original)
        XCTAssertEqual(try Data(contentsOf: backup), legacy)
        let imported = try migration.load(game.id)
        XCTAssertEqual(imported.draftArchive, game.draftArchive)
        XCTAssertEqual(imported.collegeFile(for: former.id), original.collegeFile(for: former.id))
        XCTAssertEqual(imported.collegeFile(for: former.id)?.collegeStats, collegeStats)
        XCTAssertEqual(Set(imported.prospectArchive.filed.keys), [former.id])
        let standalone = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(imported))
        XCTAssertEqual(standalone.draftArchive, game.draftArchive)

        let migrated = try Data(contentsOf: primary)
        try migration.save(imported)
        let warm = try document(Data(contentsOf: primary))
        let migratedDynasty = try XCTUnwrap(document(migrated)["dynasty"] as? [String: Any])
        XCTAssertEqual((warm["dynasty"] as? [String: Any])?["vault"] as? Data, migratedDynasty["vault"] as? Data)
        XCTAssertEqual(try Data(contentsOf: backup), migrated)

        // Damage a file after arranging a valid recovery save.
        var damaged = try document(expanded)
        var pages = try XCTUnwrap(damaged["filedDraftClasses"] as? [String: [String: Any]])
        pages[String(former.id)]?["checksum"] = 0
        damaged["filedDraftClasses"] = pages
        dynasty["vault"] = try binary(damaged)
        dynasty["expandedVault"] = nil
        envelope["dynasty"] = dynasty
        try binary(envelope).write(to: primary)
        let recovered = try migration.resume(game.id)
        XCTAssertNotNil(recovered.notice)
        XCTAssertEqual(recovered.career.draftArchive, game.draftArchive)
    }
}
