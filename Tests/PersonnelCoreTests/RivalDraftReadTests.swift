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
}
