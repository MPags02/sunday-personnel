import XCTest
@testable import PersonnelCore

final class DynastyTests: XCTestCase {
    func testThirtyYearCareerHasSolventClubsAndContinuousHistory() throws {
        var career = Career(seed: 6026)
        XCTAssertEqual(career.market?.cap, 255_000)
        let user = career.openings[1]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        for season in 0..<30 {
            for _ in 1...22 { try career.advanceWeek() }
            XCTAssertEqual(career.history.count, season + 1)
            try career.openRetention()
            XCTAssertEqual(career.market?.cap, 255_000, "Cap changed entering offseason \(season + 1)")
            try career.openFreeAgency()
            try career.resolveMarketRound()
            try career.beginDraft()
            while career.market?.phase == .draft {
                let board = try XCTUnwrap(career.draft)
                let player = try XCTUnwrap(board.board.filter { $0.teamID == nil }.max {
                    $0.report(observer: user).high < $1.report(observer: user).high
                })
                try career.chooseProspect(player.id)
            }
            try career.completeCampRoster(for: user)
            try career.startNextSeason()
            let market = try XCTUnwrap(career.market)
            XCTAssertEqual(market.cap, 255_000)
            for club in career.clubs {
                XCTAssertEqual(club.players.count, 53)
                XCTAssertLessThanOrEqual(market.committed(club), market.cap)
                XCTAssertTrue(club.players.allSatisfy { market.contracts[$0.id]?.years ?? 0 > 0 })
            }
            let ids = career.clubs.flatMap(\.players).map(\.id)
            XCTAssertEqual(Set(ids).count, 32 * 53)
            XCTAssertTrue(Set(ids).isDisjoint(with: market.freeAgents.map(\.id)))
            XCTAssertEqual(career.schedule.count, 272)
            XCTAssertEqual(career.year, 2027 + season)
        }
        XCTAssertGreaterThan(Set(career.history.map(\.champion)).count, 3)
        XCTAssertEqual(career.draftArchive?.count, 224 * 30)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(career)
        let saved = try Data(contentsOf: folder.appendingPathComponent(career.id.uuidString).appendingPathExtension("career"))
        XCTAssertEqual(try disk.load(career.id), career)
        print("30-season save: \(saved.count / 1_048_576) MiB")
        print("30-season dynasty: \(Set(career.history.map(\.champion)).count) different champions")
    }
}
