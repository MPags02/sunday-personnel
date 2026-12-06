import XCTest
@testable import PersonnelCore

final class RivalDraftReadTests: XCTestCase {
    func testARivalJudgesProspectsLeftForItsNextPickByItsScoutingRead() throws {
        var game = Career(seed: 33_801)
        try game.acceptJob(game.openings[0])
        var board = try XCTUnwrap(game.draft)
        let sequence = Array(game.clubs.indices)
        board.order = (1...2).flatMap { round in sequence.map { PickRight(year: board.year, round: round, original: $0, owner: $0) } }
        game.draft = board
        let club = game.clubs[try XCTUnwrap(sequence.first { $0 != game.userClub })]
        let nextSlot = try XCTUnwrap(board.order.indices.dropFirst(1).first { board.order[$0].owner == club.id })
        let scout = game.staffMember(.scouting, club: club.id)
        let reads = game.rivalDraftReads(for: club, on: board)
        var compared = 0, differFromHidden = 0
        for prospect in board.board where prospect.teamID == nil {
            let role = PlayerRole.preferred(at: prospect.athlete.position, in: club.plan)
            let report = prospect.rivalDraftEstimate(for: role, club: club.id, scout: scout)
            XCTAssertEqual(reads.reports[prospect.id], report)
            let listed = reads.later[prospect.athlete.position]?.first { $0.id == prospect.id }
            if (prospect.publicRank ?? 0) > nextSlot {
                XCTAssertEqual(listed?.grade, report.midpoint)
                compared += 1
                if Evaluation.grade(prospect.athlete, observer: club.id, scoutQuality: scout?.evaluation ?? 65) != report.midpoint { differFromHidden += 1 }
            } else {
                XCTAssertNil(listed)
            }
        }
        XCTAssertGreaterThan(compared, 50)
        XCTAssertGreaterThan(differFromHidden, 0)
        for (_, list) in reads.later {
            XCTAssertEqual(list.map(\.grade), list.map(\.grade).sorted(by: >))
        }
    }

    func testClockReportsStillGiveTheSameUnpickedAndLaterReadsAfterASelection() throws {
        var game = Career(seed: 33_804)
        try game.acceptJob(game.openings[0])
        var board = try XCTUnwrap(game.draft)
        let club = game.clubs[try XCTUnwrap(game.clubs.indices.first { $0 != game.userClub })]
        board.order = game.clubs.indices.map { PickRight(year: board.year, round: 1, original: $0, owner: $0) }
        let scout = game.staffMember(.scouting, club: club.id)
        var clock = DraftClockMarket(game: game)
        let original = clock.scoutingReports(for: club, scout: scout, draft: board)
        XCTAssertEqual(original, game.rivalDraftReads(for: club, on: board).reports)

        let draftedIndex = try XCTUnwrap(board.board.firstIndex { $0.teamID == nil })
        let drafted = board.board[draftedIndex].id
        board.board[draftedIndex].teamID = club.id
        board.cursor += 1
        clock.rosterChanged(for: club.id)

        let cached = clock.scoutingReports(for: club, scout: scout, draft: board)
        XCTAssertEqual(cached, original)
        let reused = game.rivalDraftReads(for: club, on: board, reusing: cached)
        let direct = game.rivalDraftReads(for: club, on: board)
        XCTAssertNil(reused.reports[drafted])
        XCTAssertEqual(reused.reports, direct.reports)
        for position in Position.allCases {
            XCTAssertEqual(reused.later[position]?.map(\.id), direct.later[position]?.map(\.id))
            XCTAssertEqual(reused.later[position]?.map(\.grade), direct.later[position]?.map(\.grade))
        }
    }

    /// A sharper scouting director's college read errs less, and a weaker one's more, across a whole class (#424).
    /// The read before any film carries the director's quality, so a good director is not pulled back onto the
    /// same noisy tape every club sees.
    func testASharperScoutingDirectorReadsTheClassMoreClosely() throws {
        var game = Career(seed: 33_803)
        try game.acceptJob(game.openings[0])
        let board = try XCTUnwrap(game.draft)
        let club = game.clubs[try XCTUnwrap(game.clubs.indices.first { $0 != game.userClub })]
        var sharp = try XCTUnwrap(game.staffMember(.scouting, club: club.id))
        var weak = sharp
        sharp.evaluation = 93
        weak.evaluation = 46
        var sharpError = 0, weakError = 0, compared = 0
        for prospect in board.board.prefix(260) where prospect.teamID == nil {
            let role = PlayerRole.preferred(at: prospect.athlete.position, in: club.plan)
            sharpError += abs(prospect.rivalDraftEstimate(for: role, club: club.id, scout: sharp).midpoint - prospect.athlete.grade)
            weakError += abs(prospect.rivalDraftEstimate(for: role, club: club.id, scout: weak).midpoint - prospect.athlete.grade)
            compared += 1
        }
        XCTAssertGreaterThan(compared, 200)
        // Across a class the gap is about a point and a half a prospect; require at least half a point.
        XCTAssertLessThan(Double(sharpError) + 0.5 * Double(compared), Double(weakError))
    }
}
