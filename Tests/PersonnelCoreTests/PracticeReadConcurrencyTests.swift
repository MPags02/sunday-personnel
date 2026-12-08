import XCTest
@testable import PersonnelCore

final class PracticeReadConcurrencyTests: XCTestCase {
    /// The practice games and passers run side by side (#576). The read must not depend on which finishes first.
    func testThePracticeReadIsTheSameEveryTimeItIsRun() throws {
        var game = Career(seed: 576)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        let rival = try XCTUnwrap(game.clubs.first { club in
            club.id != user && club.depth(at: .qb).filter { $0.weeksOut == 0 }.count >= 2
                && game.passingEnvironment(for: club.id).callCount > 0
        })
        let first = game.practiceRead(for: rival)
        XCTAssertEqual(first.lineup, game.practiceLineup(for: rival))
        XCTAssertEqual(Set(first.reads.keys), Set(rival.depth(at: .qb).filter { $0.weeksOut == 0 }.map(\.id)))
        for _ in 0..<5 { XCTAssertEqual(game.practiceRead(for: rival), first) }
        // The saved read is what a fresh run gives, and it is reused while the lineup stands.
        XCTAssertEqual(game.practiceReads(for: rival), first.reads)
        XCTAssertEqual(game.rivalPracticeReads?[rival.id], first)
        let environment = game.passingEnvironment(for: rival.id)
        XCTAssertEqual(environment.callCount, game.passingEnvironment(for: rival.id).callCount)
        XCTAssertEqual(environment.startingProjection(), game.passingEnvironment(for: rival.id).startingProjection())
    }
}
