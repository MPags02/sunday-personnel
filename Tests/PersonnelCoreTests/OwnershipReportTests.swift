import XCTest
@testable import PersonnelCore

final class OwnershipReportTests: XCTestCase {
    func testMandatesArePublishedAtReviewAndSurviveTheOffseason() throws {
        var game = Career(seed: 11)
        let original = game.openings[0]
        try game.acceptJob(original)
        game.offices[original].targetWins = 12
        game.offices[original].patience = 1
        while !game.seasonEnded { try game.advanceWeek() }
        let final = game.ownershipReport(for: original)
        XCTAssertTrue(final.target.contains("2026 target · Reach the conference final"))
        XCTAssertTrue(try XCTUnwrap(final.progress).contains("2026 final"))
        XCTAssertEqual(final.pressure, "Retention meeting · Dismissal pending")
        try game.openRetention()
        let offered = try XCTUnwrap(game.openings.first)
        XCTAssertTrue(try XCTUnwrap(game.vacancyOwnerDecision).contains("Reach the conference final"))
        let advertised = game.ownershipReport(for: offered).target
        let incumbent = game.clubs.indices.first { $0 != offered && $0 != original }!
        let incumbentTarget = game.ownershipReport(for: incumbent).target
        XCTAssertTrue(try XCTUnwrap(game.ownershipReport(for: offered).priorReview).contains("2026 club review"))
        game.staffOffice?.pressure[offered] = 1
        try game.acceptJob(offered)
        XCTAssertEqual(game.staffOffice?.pressure[offered], 0)
        XCTAssertTrue(try XCTUnwrap(game.staffOffice?.jobs.last).hasPrefix("2027"))
        XCTAssertEqual(game.ownershipReport(for: offered).target, advertised)
        try game.openFreeAgency()
        try game.beginDraft()
        while game.market?.phase == .draft {
            let prospect = try XCTUnwrap(game.draft?.board.first { $0.teamID == nil })
            try game.chooseProspect(prospect.id)
        }
        try game.completeCampRoster(for: offered)
        try game.startNextSeason()
        XCTAssertEqual(game.ownershipReport(for: offered).target, advertised)
        XCTAssertEqual(game.ownershipReport(for: incumbent).target, incumbentTarget)
        XCTAssertEqual(game.ownershipReport(for: offered).progress, "Season has not started")
        XCTAssertTrue(try XCTUnwrap(game.ownershipReport(for: offered).priorReview).contains("2026 club review"))
    }

    func testMidseasonLegacyMandateAndPlayoffStatus() throws {
        var game = Career(seed: 3)
        let club = game.openings[1]
        try game.acceptJob(club)
        game.offices[club].lastReview = "Finished with a winning record."
        game.offices[club].targetWins = 10
        while game.week < 9 { try game.advanceWeek() }
        let old = try PropertyListEncoder().encode(game)
        let saved = try PropertyListDecoder().decode(Career.self, from: old)
        let midway = saved.ownershipReport(for: club)
        XCTAssertEqual(midway.target, "2026 target · Reach the playoffs")
        XCTAssertEqual(midway.priorReview, "2025 club review · Finished with a winning record.")
        XCTAssertTrue(try XCTUnwrap(midway.progress).contains("playoff field"))
        XCTAssertEqual(game.offices[club].nextTargetAdjustment, nil)
        while game.week < 19 { try game.advanceWeek() }
        let seeds = Standings.seeds(Standings.table(game.schedule), conference: club / 16)
        XCTAssertTrue(try XCTUnwrap(game.ownershipReport(for: club).progress).contains(seeds.contains(club) ? "Earned a playoff berth" : "Missed the playoffs"))
        game.staffOffice?.secureJob = true
        game.offices[club].targetWins = 5
        XCTAssertTrue(game.ownershipReport(for: club).target.contains("Win 5 games"))
        XCTAssertEqual(game.ownershipReport(for: club).pressure, "Job security guaranteed")
    }
}
