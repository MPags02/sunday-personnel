import XCTest
@testable import PersonnelCore

final class MarketLineTests: XCTestCase {
    func testFreeAgentAndWaiverLinesUseTheSameRangeAsTheScoutingReport() throws {
        var game = try Career.firstAppointment(seed: 918)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let before = game
        let players = game.freeAgentsByStaffGrade(for: club)
        XCTAssertGreaterThan(players.count, 50)
        var uncertain = 0
        for player in players {
            let line = game.marketLine(for: player, observer: club), report = game.proScoutingReport(for: player, observer: club)
            XCTAssertEqual(line.range, report.range)
            XCTAssertEqual(line.range, game.displayedProGrade(player, observer: club).grade)
            XCTAssertEqual(line.text, "\(player.position.rawValue) · \(player.name) · \(report.range) OVR")
            if !report.lastSeasonTeammate {
                XCTAssertEqual(line.range, "\(report.low)–\(report.high)")
                if report.low < report.high { uncertain += 1 }
            }
        }
        XCTAssertGreaterThan(uncertain, 25, "Most of the market should keep a range.")
        XCTAssertEqual(game, before)
    }

    func testDraftLineStaysOverallAndFollowsNewScouting() throws {
        var game = try Career.firstAppointment(seed: 918)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let board = try XCTUnwrap(game.draft).board
        for prospect in board {
            let estimate = prospect.scoutingEstimate(observer: club), line = prospect.marketLine(observer: club)
            XCTAssertEqual(line.text, "\(prospect.athlete.position.rawValue) · \(prospect.athlete.name) · \(estimate.low)–\(estimate.high) OVR")
        }
        var prospect = try XCTUnwrap(board.first { $0.visits.isEmpty })
        let original = prospect.marketLine(observer: club)
        // A role selected on the board has its own range and leaves the overall range alone.
        prospect.boardRole = PlayerRole.options(at: prospect.athlete.position).last?.name
        XCTAssertEqual(prospect.marketLine(observer: club), original)
        // An interview narrows every read; the shown range follows once the narrower read moves a bound.
        var moved = 0
        for candidate in board.filter({ $0.visits.isEmpty }).prefix(6) {
            var trial = game
            let estimate = candidate.scoutingEstimate(observer: club), shown = candidate.marketLine(observer: club)
            try trial.scout(candidate.id, method: .interview)
            let scouted = try XCTUnwrap(trial.draft?.board.first { $0.id == candidate.id })
            XCTAssertLessThan(scouted.scoutingEstimate(observer: club).uncertainty, estimate.uncertainty)
            let line = scouted.marketLine(observer: club), now = scouted.scoutingEstimate(observer: club)
            XCTAssertEqual(line.range, "\(now.low)–\(now.high)")
            if line.range != shown.range { moved += 1 }
        }
        XCTAssertGreaterThan(moved, 0)
    }
}
