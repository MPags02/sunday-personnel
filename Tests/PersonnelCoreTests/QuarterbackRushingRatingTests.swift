import XCTest
@testable import PersonnelCore

/// A quarterback's rushing rating is shown apart from his overall (#248). The GM sees his own passers'
/// true mobility and other clubs' passers through his staff's read.
final class QuarterbackRushingRatingTests: XCTestCase {
    func testOwnPassersShowTrueMobilityAndOthersShowTheStaffRead() throws {
        var game = Career(seed: 248)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        for passer in game.clubs[user].players where passer.position == .qb {
            let rushing = try XCTUnwrap(game.quarterbackRushingRating(of: passer, observer: user))
            XCTAssertEqual(rushing.rating, Int(passer.skills.speed.rounded()))
            XCTAssertEqual(rushing.label, "Rushing")
        }
        let rivals = game.clubs.filter { $0.id != user }.flatMap { $0.players.filter { $0.position == .qb } }
        XCTAssertFalse(rivals.isEmpty)
        for passer in rivals {
            let rushing = try XCTUnwrap(game.quarterbackRushingRating(of: passer, observer: user))
            XCTAssertEqual(rushing.rating, Int(game.staffSkills(of: passer, for: user).speed.rounded()))
        }
        XCTAssertTrue(rivals.contains { game.quarterbackRushingRating(of: $0, observer: user)?.label == "Rushing · scout read" })
        let back = try XCTUnwrap(game.clubs[user].players.first { $0.position == .rb })
        XCTAssertNil(game.quarterbackRushingRating(of: back, observer: user))
    }

    func testRushingStaysOutOfTheOverall() {
        var slow = Skills(power: 74, speed: 50, technique: 72, awareness: 70, hands: 50, stamina: 70)
        let pocket = slow.grade(at: .qb)
        slow.speed = 95
        XCTAssertEqual(slow.grade(at: .qb), pocket)
    }
}
