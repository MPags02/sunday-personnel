import Foundation
import XCTest
@testable import PersonnelCore

final class PlayerGameSnapTests: XCTestCase {
    func testEachCreditedSnapGetsItsOwnFilmAfterDefensiveTouchdown() throws {
        var play = PlayEvent(id: 10, quarter: 2, seconds: 300, offenseID: 3, down: 3, toGo: 9,
                             spot: 41, kind: .interception, yards: 0)
        play.offensiveUnit = [20, 21]
        play.defensiveUnit = [10, 13]
        play.scoringTeam = 4
        play.points = 7
        play.extraPointKickerID = 14
        play.extraPointPersonnel = ExtraPointPersonnel(kicking: [14, 15, 16, 13], rushing: [21, 22])
        var game = GameRecord(homeID: 3, awayID: 4)
        game.append(play)
        let reopened = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(reopened.snaps(for: 13).map(\.id), ["10", "10-pat"])
        let protected = try XCTUnwrap(reopened.snaps(for: 13).last?.extraPoint)
        XCTAssertEqual(protected.role, "Kick protection")
        XCTAssertEqual(protected.kickingClub, 4)
        XCTAssertEqual(protected.result, "Extra point good")
        for (id, role) in [(14, "Kicker"), (15, "Holder"), (16, "Long snapper"), (22, "Kick rush")] {
            let kicks = reopened.snaps(for: id)
            XCTAssertEqual(kicks.count, 1)
            XCTAssertEqual(kicks.first?.extraPoint?.role, role)
        }
        for (id, line) in reopened.players { XCTAssertEqual(reopened.snaps(for: id).count, line.snaps) }
        XCTAssertTrue(reopened.snaps(for: 92).isEmpty)

        play.points = 6
        var miss = GameRecord(homeID: 3, awayID: 4)
        miss.append(play)
        XCTAssertEqual(miss.snaps(for: 15).first?.extraPoint?.result, "Extra point missed")
        play.extraPointPersonnel = nil
        var legacy = GameRecord(homeID: 3, awayID: 4)
        legacy.append(play)
        XCTAssertTrue(legacy.snaps(for: 14).isEmpty)
        XCTAssertEqual(legacy.snaps(for: 13).map(\.id), ["10"])
        XCTAssertEqual(legacy.players[14]?.kickScoring?.extraPointAttempts, 1)
    }
}
