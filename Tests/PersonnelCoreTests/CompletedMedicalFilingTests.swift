import Foundation
import XCTest
@testable import PersonnelCore

final class CompletedMedicalFilingTests: XCTestCase {
    func testCompletedActiveReportsMigrateAndKeepAnOpenInjuryLive() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let control = CareerDisk(directory: folder)
        let trial = CareerDisk(directory: folder, fileAllCompletedMedical: true)
        var game = Career(seed: 64511)
        try game.acceptJob(game.openings[1])
        let club = try XCTUnwrap(game.userClub)
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.position == .qb })
        let athlete = game.clubs[club].players[index]
        game.clubs[club].players[index].weeksOut = 2
        let old = InjuryRecord(year: game.year - 2, week: 5, club: club, expectedWeeks: 4, preseason: false,
                               followUp: .init(position: .qb, otherStarters: nil, adjustment: 0,
                                               elapsed: 4, clearance: "Week 9"))
        let open = InjuryRecord(year: game.year - 1, week: 17, club: club, expectedWeeks: 2, preseason: false,
                                followUp: .init(position: .qb, otherStarters: nil, adjustment: 0))
        game.injuriesByPlayer = [athlete.id: [old, open]]
        game.playerHistory = [:]

        let primary = folder.appendingPathComponent(game.id.uuidString).appendingPathExtension("career")
        let backup = primary.deletingPathExtension().appendingPathExtension("backup")
        try control.save(game)
        let original = try Data(contentsOf: primary)
        let before = try trial.load(game.id)
        XCTAssertNil(before.medicalArchive.filed[athlete.id])
        XCTAssertEqual(before.medicalArchive.live?[athlete.id], [old, open])

        try trial.save(before)
        let migrated = try Data(contentsOf: primary)
        XCTAssertEqual(try Data(contentsOf: backup), original)
        // Saving the same in-memory value must reuse the validated filed payload, too.
        try trial.save(before)
        XCTAssertEqual(try vault(try Data(contentsOf: primary)), try vault(migrated))

        var after = try trial.load(game.id)
        XCTAssertEqual(try after.medicalArchive.filed[athlete.id]?.read(), [old])
        XCTAssertEqual(after.medicalArchive.live?[athlete.id], [open])
        XCTAssertEqual(after.injuriesByPlayer, before.injuriesByPlayer)
        XCTAssertEqual(after.medicalHistory(for: athlete.id), before.medicalHistory(for: athlete.id))
        let rival = (club + 1) % game.clubs.count
        XCTAssertEqual(after.evaluation(of: athlete, for: rival).estimate, before.evaluation(of: athlete, for: rival).estimate)
        XCTAssertEqual(after.agentEvaluation(of: athlete, for: rival), before.agentEvaluation(of: athlete, for: rival))

        let warmOriginal = try Data(contentsOf: primary)
        var expected = before
        expected.recoverMedicalTime(weeks: 2, ending: "Week 2")
        after.recoverMedicalTime(weeks: 2, ending: "Week 2")
        XCTAssertEqual(after.injuriesByPlayer, expected.injuriesByPlayer)
        XCTAssertEqual(after.medicalArchive.live?[athlete.id]?.last?.followUp?.clearance, "Week 2")
        try trial.save(after)
        let warm = try Data(contentsOf: primary)
        XCTAssertEqual(try vault(warm), try vault(warmOriginal))
        XCTAssertEqual(try Data(contentsOf: backup), warmOriginal)
        XCTAssertEqual(try trial.load(game.id).injuriesByPlayer, expected.injuriesByPlayer)
    }

    func testFiledValuationTotalsMatchFullReportsAndRecoverFromUnusableIndexes() throws {
        let old = InjuryRecord(year: 2027, week: 2, club: 0, expectedWeeks: 8, preseason: false)
        let resolved = InjuryRecord(year: 2028, week: 3, club: 0, expectedWeeks: 6, preseason: false,
                                    followUp: .init(position: .qb, otherStarters: nil, adjustment: 0,
                                                    elapsed: 4, clearance: "Week 7"))
        let gameOnly = InjuryRecord(year: 2029, week: 10, club: 0, expectedWeeks: 0, preseason: false)
        let live = InjuryRecord(year: 2030, week: 1, club: 0, expectedWeeks: 3, preseason: false)
        let closed = [old, resolved, gameOnly]
        let page = try FiledMedicalReports(closed)

        // Reopen the newly saved shape and the original three-key page.
        let stored = try PropertyListEncoder().encode(page)
        var fields = try XCTUnwrap(PropertyListSerialization.propertyList(from: stored, format: nil) as? [String: Any])
        func decode(_ fields: [String: Any]) throws -> FiledMedicalReports {
            let encoded = try PropertyListSerialization.data(fromPropertyList: fields, format: .binary, options: 0)
            return try PropertyListDecoder().decode(FiledMedicalReports.self, from: encoded)
        }
        let restored = try decode(fields)
        let index = try XCTUnwrap(fields.removeValue(forKey: "valuationIndex") as? [String: Any])
        let legacy = try decode(fields)
        var damaged = index
        let checksum = try XCTUnwrap((damaged["checksum"] as? NSNumber)?.uint64Value)
        damaged["checksum"] = NSNumber(value: checksum ^ 1)
        fields["valuationIndex"] = damaged
        let recovered = try decode(fields)
        fields["valuationIndex"] = "malformed index"
        let malformed = try decode(fields)

        XCTAssertEqual(restored, page)
        XCTAssertNotEqual(restored, legacy)
        XCTAssertEqual(recovered, legacy)
        XCTAssertEqual(malformed, legacy)
        for candidate in [restored, legacy, recovered, malformed] {
            try candidate.validate()
            XCTAssertEqual(try candidate.read(), closed)
            var archive = MedicalReportArchive(wrappedValue: [7: [live]])
            archive.filed[7] = candidate
            let recent = archive.valuationTotals(for: 7, since: 2028)
            XCTAssertEqual(recent.count, 2)
            XCTAssertEqual(recent.weeks, 7)
            XCTAssertEqual(archive.valuationTotals(for: 7, since: 2027).weeks, 15)
            XCTAssertEqual(archive.valuationTotals(for: 7, since: 2029).count, 1)
            XCTAssertEqual(archive.valuationTotals(for: 7, since: 2031).count, 0)
            XCTAssertEqual(archive.valuationTotals(for: 8, since: 2027).count, 0)
        }
    }

    private struct Envelope: Decodable {
        struct Dynasty: Decodable, Equatable {
            let vault: Data?
            let expandedVault: Int?
            let vaultBlocks: SeasonVaultBlocks?
        }
        let dynasty: Dynasty
    }

    private func vault(_ data: Data) throws -> Envelope.Dynasty {
        try PropertyListDecoder().decode(Envelope.self, from: data).dynasty
    }
}
