import XCTest
@testable import PersonnelCore

/// A run that ends in the field of play was stopped by someone, also after a broken first tackle or an open-field gain (#373).
final class RunFinisherTests: XCTestCase {
    func testEveryRunStoppedInTheFieldNamesItsTacklerAndTheSecondaryFinishesLongRuns() throws {
        let clubs = Career(seed: 64513).clubs
        let positions = Dictionary(clubs.flatMap(\.players).map { ($0.id, $0.position) }, uniquingKeysWith: { first, _ in first })
        var broken = 0, long = 0, longBySecondary = 0
        for index in 0..<10 {
            var game = try FootballGame(home: clubs[index * 2], away: clubs[index * 2 + 1], seed: UInt64(7_300 + index))
            for play in game.finish().events where play.kind == .run && play.tackleEligible && play.points == 0
                && play.ranOutOfBounds != true && play.contactFumble == nil && play.offensiveHolding == nil {
                let credit = try XCTUnwrap(play.tackle, "Play \(play.id) ended in the field with no tackler.")
                XCTAssertTrue(play.defensiveUnit.contains(credit.playerID))
                if let first = play.firstRunContact, first.escaped {
                    broken += 1
                    XCTAssertNotEqual(credit.playerID, first.defenderID, "The defender he broke away from did not stop him.")
                }
                if play.yards >= 10 {
                    long += 1
                    if [.s, .cb].contains(positions[credit.playerID]) { longBySecondary += 1 }
                }
            }
        }
        XCTAssertGreaterThan(broken, 0)
        XCTAssertGreaterThan(long, 0)
        XCTAssertGreaterThan(Double(longBySecondary) / Double(long), 0.5, "Safeties and corners finish most long runs.")
    }

    func testTheFinisherComesFromDeeperTheFartherTheRunGoes() {
        XCTAssertGreaterThan(PlayEvent.runFinisherWeight(.lb, yards: 5), PlayEvent.runFinisherWeight(.lb, yards: 25))
        XCTAssertGreaterThan(PlayEvent.runFinisherWeight(.dt, yards: 5), PlayEvent.runFinisherWeight(.dt, yards: 25))
        XCTAssertGreaterThan(PlayEvent.runFinisherWeight(.cb, yards: 25), PlayEvent.runFinisherWeight(.cb, yards: 5))
        XCTAssertGreaterThan(PlayEvent.runFinisherWeight(.s, yards: 25), PlayEvent.runFinisherWeight(.s, yards: 5))
        for position in [Position.qb, .rb, .wr, .te, .ot, .og, .c, .k, .p] {
            XCTAssertEqual(PlayEvent.runFinisherWeight(position, yards: 12), 0)
        }
    }
}
