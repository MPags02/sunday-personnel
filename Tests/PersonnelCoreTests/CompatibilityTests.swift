import XCTest
@testable import PersonnelCore

final class CompatibilityTests: XCTestCase {
    func testDeletingASavedCareerRemovesOnlyItsFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        var gone = Career(seed: 918), kept = Career(seed: 919)
        try gone.acceptJob(gone.openings[0])
        try kept.acceptJob(kept.openings[0])
        // Two saves each, so the deleted career has a backup on disk as well.
        for _ in 0..<2 {
            try disk.save(gone)
            try disk.save(kept)
        }
        XCTAssertEqual(Set(try disk.ids()), [gone.id, kept.id])

        try disk.delete(gone.id)

        XCTAssertEqual(try disk.ids(), [kept.id])
        let left = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(left.contains { $0.hasPrefix(gone.id.uuidString) }, "\(left)")
        XCTAssertThrowsError(try disk.load(gone.id))
        XCTAssertEqual(try disk.load(kept.id).id, kept.id)
        // Deleting a career that is not there is not an error.
        XCTAssertNoThrow(try disk.delete(gone.id))
    }

    func testOffseasonCalendarAndHistoricalCareerLabelsAgree() throws {
        var game = Career(seed: 918)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try game.acceptJob(game.openings[0])
        XCTAssertEqual(game.calendarPeriod, "Week 1")
        XCTAssertEqual(game.personnelYear, 2026)
        let player = try XCTUnwrap(game.draft?.board.first?.id)
        try game.scout(player, method: .interview)
        var early = try XCTUnwrap(game.draft?.board.first?.visits.first)
        XCTAssertEqual(early.dateLabel, "2026 · Week 1")
        early.filedOn = nil
        XCTAssertEqual(early.dateLabel, "2026 · Week 1")
        game.week = 23
        game.market?.phase = .draft
        try game.scout(player, method: .workout)
        var spring = try XCTUnwrap(game.draft?.board.first?.visits.last)
        XCTAssertEqual(spring.dateLabel, "2027 · Draft")
        spring.filedOn = nil
        XCTAssertEqual(spring.dateLabel, "After the 2026 season")
        game.market?.phase = .review
        XCTAssertEqual(game.personnelYear, 2026)
        XCTAssertEqual(game.calendarPeriod, "Season review")
        for phase in [LeaguePhase.retention, .freeAgency, .draft, .camp] {
            game.market?.phase = phase
            XCTAssertEqual(game.personnelYear, 2027)
            XCTAssertEqual(game.calendarPeriod, phase.rawValue)
        }
        try disk.save(game)
        let title = try disk.label(for: game.id)
        XCTAssertTrue(title.hasSuffix("2027 · Training camp"))
        let url = directory.appendingPathComponent(game.id.uuidString + ".summary")
        var summary = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        summary.removeValue(forKey: "usesPersonnelYear")
        summary["label"] = title.replacingOccurrences(of: "2027", with: "2026")
        try PropertyListSerialization.data(fromPropertyList: summary, format: .binary, options: 0).write(to: url)
        XCTAssertEqual(try disk.label(for: game.id), title)
        XCTAssertEqual(try disk.load(game.id), game)
    }

    func testHistoricBinarySourceSaveResumesThroughNextSeason() throws {
        guard let path = ProcessInfo.processInfo.environment["SUNDAY_LEGACY_SAVE"] else {
            throw XCTSkip("The compatibility job supplies a career created by the historical game.")
        }
        let fixture = URL(fileURLWithPath: path)
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: copy) }
        let disk = CareerDisk(directory: copy)
        let historic = CareerDisk(directory: fixture)
        let id = try XCTUnwrap(historic.ids().first)
        let transfer = try historic.export(id)
        _ = try disk.install(disk.previewImport(transfer.data))
        XCTAssertEqual(try disk.export(id).data, transfer.data)
        var game = try disk.load(id)
        XCTAssertEqual(game.market?.phase, .retention)
        XCTAssertEqual(game.market?.cap, 265_200)
        let champion = try XCTUnwrap(game.history.first?.champion)
        let club = try XCTUnwrap(game.userClub)
        try game.openFreeAgency()
        try game.resolveMarketRound()
        try game.beginDraft()
        while game.market?.phase == .draft {
            let prospect = try XCTUnwrap(game.draft?.board.first { $0.teamID == nil })
            try game.chooseProspect(prospect.id)
        }
        try game.completeCampRoster(for: club)
        try game.startNextSeason()
        try game.advanceWeek()
        try disk.save(game)
        let restored = try disk.load(id)
        XCTAssertEqual(restored, game)
        XCTAssertEqual(restored.history.first?.champion, champion)
        XCTAssertEqual(restored.week, 2)
        XCTAssertEqual(restored.year, 2027)
        XCTAssertEqual(restored.market?.cap, 265_200)
    }
}
