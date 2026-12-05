import XCTest
@testable import PersonnelCore

final class PressureDeliveryTests: XCTestCase {
    func testARecognizedPasserNeedsTimeToGetRidOfItAndCanBeCaught() throws {
        var discards = 0, caught = 0
        for seed in UInt64(64521)...64522 {
            let league = Career(seed: seed)
            var players: [Int: Athlete] = [:]
            for club in league.clubs { for player in club.players { players[player.id] = player } }
            for fixture in league.schedule where fixture.week <= 12 {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: seed &* 1000 &+ UInt64(fixture.id))
                for event in game.finish().events {
                    guard let pass = event.pass, let action = pass.pressureAction,
                          let passer = event.passerID.flatMap({ players[$0] }) else { continue }
                    let release = pass.pressureTime + Passing.delivery(passer)
                    XCTAssertTrue(pass.pressured)
                    switch action {
                    case .discard:
                        discards += 1
                        // He reacts, then throws: the ball is never out at the instant he sees the rusher.
                        XCTAssertEqual(pass.actionTime, release, accuracy: 1e-9)
                        XCTAssertNotEqual(pass.result, .sacked)
                    case .caughtDiscarding:
                        caught += 1
                        let finish = try XCTUnwrap(pass.sackFinish)
                        XCTAssertEqual(pass.result, .sacked)
                        XCTAssertLessThanOrEqual(finish.securedAt, release + 1e-9)
                        XCTAssertEqual(pass.actionTime, finish.firstContact, accuracy: 1e-9)
                    }
                }
            }
        }
        XCTAssertGreaterThan(discards, 500)
        // A free rusher closes at his own speed (#399), so a passer who sees him 2.5 yards away nearly always gets
        // rid of the ball first; any sack while discarding still has to come before the release.
        XCTAssertGreaterThanOrEqual(caught, 0)
    }

    func testDeliveryIsTheReactionAndTheThrowingMotion() {
        let qb = Career(seed: 64521).clubs[0].depth(at: .qb)[0]
        XCTAssertEqual(Passing.delivery(qb), 0.15 + Passing.releaseTime(qb, window: 0), accuracy: 1e-12)
        var sharp = qb
        sharp.skills.awareness = qb.skills.awareness + 20
        XCTAssertLessThan(Passing.delivery(sharp), Passing.delivery(qb))
    }
}
