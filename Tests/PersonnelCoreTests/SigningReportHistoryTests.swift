import XCTest
@testable import PersonnelCore

final class SigningReportHistoryTests: XCTestCase {
    func testVersionElevenMigrationKeepsEveryReportAndRecoversDamagedPages() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        var game = Career(seed: 918)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let personnel = game.currentPersonnel()
        let prospects = try XCTUnwrap(game.draft?.board).filter { personnel[$0.id] == nil }
        var former = try XCTUnwrap(prospects.first)
        former.collegeClassYear = game.year - 2
        let current = try XCTUnwrap(game.clubs[club].players.first)
        let recent = try XCTUnwrap(prospects.dropFirst().first)
        let terms = try XCTUnwrap(game.market?.contracts[current.id])
        let old = SigningReport(year: game.year - 2, week: 3, club: club, bidders: 3,
                                terms: terms, reason: "Expected to start", roundBidders: 5,
                                previousTarget: recent.id, releasedPlayerID: current.id)
        let new = SigningReport(year: game.year - 1, week: 1, club: club, bidders: 1,
                                terms: terms, reason: "Accepted the offer")
        let reports = [former.id: old, current.id: old, recent.id: new]

        // Make an existing V11 dynasty, then substitute its inline signings as written by that version.
        game.draftArchive = [former.id: former]
        game.playerHistory = [:]
        try disk.save(game)
        let primary = directory.appendingPathComponent(game.id.uuidString + ".career")
        let backup = directory.appendingPathComponent(game.id.uuidString + ".backup")
        var envelope = try document(Data(contentsOf: primary))
        XCTAssertEqual(envelope["version"] as? Int, 11)
        var dynasty = try XCTUnwrap(envelope["dynasty"] as? [String: Any])
        var live = try document(XCTUnwrap(dynasty["live"] as? Data))
        var market = try XCTUnwrap(live["market"] as? [String: Any])
        market["signings"] = try document(PropertyListEncoder().encode(reports))
        live["market"] = market
        dynasty["live"] = try binary(live)
        envelope["dynasty"] = dynasty
        let legacy = try binary(envelope)
        try legacy.write(to: primary)
        let reopened = try disk.load(game.id)
        XCTAssertEqual(reopened.market?.signings, reports)
        XCTAssertEqual(reopened.market?.signingHistory.live?.count, 3)

        try disk.save(reopened)
        let first = try Data(contentsOf: primary)
        XCTAssertEqual(try Data(contentsOf: backup), legacy)
        envelope = try document(first)
        XCTAssertEqual(envelope["version"] as? Int, 12)
        dynasty = try XCTUnwrap(envelope["dynasty"] as? [String: Any])
        let restored = try disk.load(game.id)
        let restoredMarket = try XCTUnwrap(restored.market)
        XCTAssertEqual(restoredMarket.signings, reports)
        XCTAssertEqual(restoredMarket.signingHistory.live, [current.id: old, recent.id: new])
        XCTAssertEqual(restoredMarket.signingReport(for: former.id), old)
        XCTAssertEqual(restored.collegeFile(for: former.id), reopened.collegeFile(for: former.id))
        XCTAssertEqual(restored, reopened)

        let transferable = try disk.export(game.id)
        let otherDirectory = directory.appendingPathComponent("imported")
        let otherDisk = CareerDisk(directory: otherDirectory)
        let candidate = try otherDisk.previewImport(transferable.data)
        _ = try otherDisk.install(candidate)
        XCTAssertEqual(try otherDisk.load(game.id), reopened)

        try disk.save(restored)
        let warm = try XCTUnwrap(document(Data(contentsOf: primary))["dynasty"] as? [String: Any])
        XCTAssertEqual(warm["filedSignings"] as? NSDictionary, dynasty["filedSignings"] as? NSDictionary)
        XCTAssertEqual(try Data(contentsOf: backup), first)

        var pages = try XCTUnwrap(dynasty["filedSignings"] as? [String: [String: Any]])
        let bucket = String(SigningReportHistory.bucket(for: former.id))
        pages[bucket]?["checksum"] = 0
        dynasty["filedSignings"] = pages
        envelope["dynasty"] = dynasty
        try binary(envelope).write(to: primary)
        let recovered = try disk.resume(game.id)
        XCTAssertNotNil(recovered.notice)
        XCTAssertEqual(recovered.career, reopened)

        var returned = recovered.career
        returned.market?.freeAgents.append(former.athlete)
        let changed = SigningReport(year: game.year, week: 7, club: club, bidders: 2,
                                    terms: terms, reason: "Returned to the player pool")
        returned.market?.recordSigning(changed, for: former.id)
        let returnedMarket = try XCTUnwrap(returned.market)
        XCTAssertTrue(returnedMarket.hasNewSigning(for: club, since: restoredMarket))
        XCTAssertFalse(restoredMarket.hasNewSigning(for: club, since: restoredMarket))
        try disk.save(returned)
        let returnedFromDisk = try XCTUnwrap(disk.load(game.id).market)
        XCTAssertEqual(returnedFromDisk.signingReport(for: former.id), changed)
        XCTAssertTrue(returnedFromDisk.signingHistory.filed.isEmpty)
        XCTAssertEqual(returnedFromDisk.signings, [former.id: changed, current.id: old, recent.id: new])
        let standalone = try JSONDecoder().decode(LeagueMarket.self, from: JSONEncoder().encode(restoredMarket))
        XCTAssertEqual(standalone.signings, reports)
    }

    private func document(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    private func binary(_ value: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }
}
