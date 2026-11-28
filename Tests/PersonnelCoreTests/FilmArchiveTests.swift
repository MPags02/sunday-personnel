import XCTest
@testable import PersonnelCore

final class FilmArchiveTests: XCTestCase {
    func testArchiveSeparatesKickDistanceFromGainsAndPreservesMatchupEvidence() throws {
        var career = Career(seed: 211)
        try career.acceptJob(career.openings[0])
        let user = try XCTUnwrap(career.userClub)
        let fixture = try XCTUnwrap(career.schedule.first { $0.includes(user) })
        let tackle = try XCTUnwrap(career.clubs[fixture.home].depth(at: .ot).first)
        let rusher = try XCTUnwrap(career.clubs[fixture.away].depth(at: .edge).first)
        var game = GameRecord(homeID: fixture.home, awayID: fixture.away)
        func event(_ id: Int, _ kind: PlayKind, _ yards: Int) -> PlayEvent {
            PlayEvent(id: id, quarter: 4, seconds: 100 - id, offenseID: fixture.home, down: 3, toGo: 8, spot: 24, kind: kind, yards: yards)
        }
        for i in 0..<3 {
            var play = event(i, .sack, -6)
            play.blockerID = tackle.id
            play.rusherID = rusher.id
            play.pass = PassEvidence(lookedDeep: true, target: nil, routeTime: 3.5, pressureTime: 2.1, actionTime: 2.2,
                                     separated: false, pressured: true, result: .sacked, yards: -6)
            game.events.append(play)
        }
        game.events.append(event(3, .completion, 23))
        game.events.append(event(4, .interception, 0))
        game.events.append(event(5, .punt, 61))
        career.fileGame(game, fixture: fixture)
        let file = try XCTUnwrap(career.archivedGame(for: fixture))
        XCTAssertEqual(file.plays.map(\.id), [2, 3, 4])
        XCTAssertEqual(file.reviewPlayID, 2)
        for token in [tackle.name, rusher.name, "3 charted snaps"] { XCTAssertTrue(file.reviewNote?.contains(token) == true) }
    }
}
