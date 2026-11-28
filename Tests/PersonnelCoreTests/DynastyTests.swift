import XCTest
@testable import PersonnelCore

final class DynastyTests: XCTestCase {
    func testThirtyYearCareerHasSolventClubsAndContinuousHistory() throws {
        var career = Career(seed: 6026)
        let user = career.openings[1]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        for season in 0..<30 {
            for _ in 1...22 { try career.advanceWeek() }
            XCTAssertEqual(career.history.count, season + 1)
            try career.openRetention()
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
        print("30-season dynasty: \(Set(career.history.map(\.champion)).count) different champions")
    }
}
