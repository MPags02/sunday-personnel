import XCTest
@testable import PersonnelCore

final class CompatibilityTests: XCTestCase {
    func testHistoricBinarySourceSaveResumesThroughNextSeason() throws {
        guard let path = ProcessInfo.processInfo.environment["SUNDAY_LEGACY_SAVE"] else {
            throw XCTSkip("The compatibility job supplies a career created by the historical game.")
        }
        let fixture = URL(fileURLWithPath: path)
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.copyItem(at: fixture, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let disk = CareerDisk(directory: copy)
        let id = try XCTUnwrap(disk.ids().first)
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
