import XCTest
@testable import PersonnelCore

final class RivalDraftReadTests: XCTestCase {
    func testARivalJudgesProspectsLeftForItsNextPickByItsScoutingRead() throws {
        var game = Career(seed: 33_801)
        try game.acceptJob(game.openings[0])
        var board = try XCTUnwrap(game.draft)
        let sequence = Array(game.clubs.indices)
        board.order = (1...2).flatMap { round in sequence.map { PickRight(year: board.year, round: round, original: $0, owner: $0) } }
        let club = game.clubs[try XCTUnwrap(sequence.first { $0 != game.userClub })]
        let nextSlot = try XCTUnwrap(board.order.indices.dropFirst(1).first { board.order[$0].owner == club.id })
        let unavailable = try XCTUnwrap(board.board.indices.first { (board.board[$0].publicRank ?? 0) > nextSlot })
        board.board[unavailable].teamID = club.id
        let scout = game.staffMember(.scouting, club: club.id)
        let reads = game.rivalDraftReads(for: club, on: board, scout: scout)
        XCTAssertEqual(reads.reports.map(\.index), board.board.indices.filter { board.board[$0].teamID == nil })

        var expected: [Position: [(id: Int, grade: Int)]] = [:]
        var compared = 0, differFromHidden = 0
        for (index, estimate) in reads.reports {
            let prospect = board.board[index]
            let position = prospect.athlete.position
            let role = PlayerRole.preferred(at: position, in: club.plan)
            let report = prospect.rivalDraftEstimate(for: role, club: club.id, scout: scout)
            XCTAssertEqual(estimate, report)
            if (prospect.publicRank ?? 0) > nextSlot {
                expected[position, default: []].append((id: prospect.id, grade: report.midpoint))
                compared += 1
                if Evaluation.grade(prospect.athlete, observer: club.id, scoutQuality: scout?.evaluation ?? 65) != report.midpoint {
                    differFromHidden += 1
                }
            }
        }
        XCTAssertGreaterThan(compared, 50)
        XCTAssertGreaterThan(differFromHidden, 0)

        for position in Position.allCases {
            let fullOrder = (expected[position] ?? []).sorted {
                $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade
            }
            for prospect in board.board where prospect.athlete.position == position {
                let expectedAlternative = fullOrder.first { $0.id != prospect.id }
                let preparedAlternative = reads.later[position]?.best(excluding: prospect.id)
                XCTAssertEqual(preparedAlternative?.id, expectedAlternative?.id)
                XCTAssertEqual(preparedAlternative?.grade, expectedAlternative?.grade)
            }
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
