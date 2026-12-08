import Foundation
import XCTest
@testable import PersonnelCore

final class CompletedFilmFilingTests: XCTestCase {
    func testDefaultWriterMigratesCompletedFilmAndKeepsWarmVaultBytes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var career = try Career.firstAppointment(seed: 2205)
        try career.acceptJob(career.openings[0])
        let prior = try XCTUnwrap(career.clubFilmArchive.first { $0.year < career.year && !$0.plays.isEmpty })
        let personnel = career.currentPersonnel()
        var prospect = try XCTUnwrap(career.draft?.board.first { personnel[$0.id] == nil && career.market?.contracts[$0.id] == nil })
        prospect.collegeClassYear = career.year - 2
        career.draftArchive = [prospect.id: prospect]

        let legacy = CareerDisk(directory: directory, fileCompletedFilm: false)
        try legacy.save(career)
        let primary = directory.appendingPathComponent(career.id.uuidString + ".career")
        let backup = directory.appendingPathComponent(career.id.uuidString + ".backup")
        let baselineBytes = try Data(contentsOf: primary)
        XCTAssertFalse(try XCTUnwrap(legacy.load(career.id).clubFilmArchive.first { $0.id == prior.id }).hasFiledPlays)

        let disk = CareerDisk(directory: directory)
        try disk.save(disk.load(career.id))
        XCTAssertEqual(try Data(contentsOf: backup), baselineBytes)
        let migrated = try Data(contentsOf: primary)
        XCTAssertNotEqual(try vault(migrated), try vault(baselineBytes))
        XCTAssertEqual(try PropertyListDecoder().decode(ArchiveEnvelope.self, from: migrated).version, 11)
        let reopened = try disk.load(career.id)
        XCTAssertEqual(try reopened.prospectArchive.filed[prospect.id]?.read(player: prospect.id), prospect)
        let archived = try XCTUnwrap(reopened.clubFilmArchive.first { $0.id == prior.id })
        XCTAssertTrue(archived.hasFiledPlays)
        XCTAssertEqual(reopened, career)
        XCTAssertEqual(archived.loadPlayback().clips, prior.loadPlayback().clips)
        XCTAssertEqual(archived.loadPlayback().summary, prior.loadPlayback().summary)

        var advanced = reopened
        try advanced.advanceWeek()
        try disk.save(advanced)
        XCTAssertEqual(try vault(Data(contentsOf: primary)), try vault(migrated))
        XCTAssertEqual(try Data(contentsOf: backup), migrated)
        let nextWeek = try disk.load(career.id)
        XCTAssertEqual(nextWeek, advanced)
        let activeFilm = nextWeek.clubFilmArchive.filter { $0.year == nextWeek.year && !$0.plays.isEmpty }
        XCTAssertFalse(activeFilm.isEmpty)
        XCTAssertTrue(activeFilm.allSatisfy { !$0.hasFiledPlays })

        // Existing readers can restore a previously validated filed save if the primary fails.
        try Data([0, 1, 2]).write(to: primary)
        let recovered = try legacy.resume(career.id)
        XCTAssertNotNil(recovered.notice)
        XCTAssertEqual(recovered.career, reopened)
    }

    private struct ArchiveEnvelope: Decodable {
        struct Dynasty: Decodable, Equatable {
            let vault: Data?
            let expandedVault: Int?
            let vaultBlocks: SeasonVaultBlocks?
        }
        let version: Int
        let dynasty: Dynasty
    }

    private func vault(_ bytes: Data) throws -> ArchiveEnvelope.Dynasty {
        let payload = try PropertyListDecoder().decode(ArchiveEnvelope.self, from: bytes).dynasty
        XCTAssertTrue(payload.vault != nil || payload.vaultBlocks != nil)
        return payload
    }
}
