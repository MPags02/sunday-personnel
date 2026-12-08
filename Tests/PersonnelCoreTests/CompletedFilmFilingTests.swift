import XCTest
@testable import PersonnelCore

final class CompletedFilmFilingTests: XCTestCase {
    func testTrialMigratesCompletedFilmAndKeepsWarmVaultBytes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var career = try Career.firstAppointment(seed: 2205)
        try career.acceptJob(career.openings[0])
        let prior = try XCTUnwrap(career.clubFilmArchive.first { $0.year < career.year && !$0.plays.isEmpty })
        let baseline = CareerDisk(directory: directory)
        try baseline.save(career)
        let primary = directory.appendingPathComponent(career.id.uuidString + ".career")
        let backup = directory.appendingPathComponent(career.id.uuidString + ".backup")
        let baselineBytes = try Data(contentsOf: primary)
        XCTAssertFalse(try XCTUnwrap(baseline.load(career.id).clubFilmArchive.first { $0.id == prior.id }).hasFiledPlays)

        let experiment = CareerDisk(directory: directory, fileCompletedFilm: true)
        try experiment.save(experiment.load(career.id))
        XCTAssertEqual(try Data(contentsOf: backup), baselineBytes)
        let migrated = try Data(contentsOf: primary)
        XCTAssertNotEqual(try vault(migrated), try vault(baselineBytes))
        let reopened = try experiment.load(career.id)
        let archived = try XCTUnwrap(reopened.clubFilmArchive.first { $0.id == prior.id })
        XCTAssertTrue(archived.hasFiledPlays)
        XCTAssertEqual(reopened, career)
        XCTAssertEqual(archived.loadPlayback().clips, prior.loadPlayback().clips)
        XCTAssertEqual(archived.loadPlayback().summary, prior.loadPlayback().summary)

        var advanced = reopened
        try advanced.advanceWeek()
        try experiment.save(advanced)
        XCTAssertEqual(try vault(Data(contentsOf: primary)), try vault(migrated))
        XCTAssertEqual(try Data(contentsOf: backup), migrated)
        XCTAssertEqual(try experiment.load(career.id), advanced)

        // Existing readers can restore a previously validated filed save if the primary fails.
        try Data([0, 1, 2]).write(to: primary)
        let recovered = try baseline.resume(career.id)
        XCTAssertNotNil(recovered.notice)
        XCTAssertEqual(recovered.career, reopened)
    }

    private func vault(_ bytes: Data) throws -> Data {
        let fields = try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
        let dynasty = try XCTUnwrap(fields["dynasty"] as? [String: Any])
        return try XCTUnwrap(dynasty["vault"] as? Data)
    }
}
