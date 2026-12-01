import XCTest
@testable import PersonnelCore

final class BoardRatingOrderTests: XCTestCase {
    func testOnlyAnExplicitBoardRoleReordersTheSameIndividualRatings() throws {
        var game = Career(seed: 88_328)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let board = try XCTUnwrap(game.draft?.board)
        for (position, job) in [(Position.og, "Movement blocker"), (.ot, "Pass protector"),
                                (.wr, "Possession receiver"), (.cb, "Zone coverage")] {
            var branch = game
            let player = try XCTUnwrap(board.first { $0.athlete.position == position })
            let role = try XCTUnwrap(PlayerRole.options(at: position).first { $0.name == job })
            try branch.scout(player.id, method: .workout)
            let i = try XCTUnwrap(branch.draft?.board.firstIndex { $0.id == player.id })
            let before = try XCTUnwrap(branch.draft?.board[i])
            let normal = before.individualRatings(observer: club)
            XCTAssertEqual(before.boardSkillRatings(observer: club), normal)
            try branch.setBoardRole(role.name, for: player.id)
            let filed = try XCTUnwrap(branch.draft?.board[i])
            let ordered = filed.boardSkillRatings(observer: club)
            XCTAssertEqual(ordered.sorted { $0.id < $1.id }, normal.sorted { $0.id < $1.id })
            if position == .og { XCTAssertEqual(ordered.prefix(2).map(\.label), ["Movement speed", "Anchor strength"]) }
            if position == .ot { XCTAssertTrue(["Movement speed", "Anchor strength"].contains(ordered[0].label)) }
            if position == .wr { XCTAssertEqual(ordered[0].label, "Catching") }
            if position == .cb { XCTAssertTrue(["Play recognition", "Coverage technique"].contains(ordered[0].label)) }
            try branch.setBoardRole(nil, for: player.id)
            XCTAssertEqual(try XCTUnwrap(branch.draft?.board[i]).boardSkillRatings(observer: club), normal)
        }
    }
}
