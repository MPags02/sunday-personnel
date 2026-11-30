import XCTest
@testable import PersonnelCore

final class FieldPositionFilmTests: XCTestCase {
    func testTheLineToGainAndPossessionSetTheCompactFieldLabel() throws {
        func snap(at spot: Int, toGo: Int, kind: PlayKind = .run) -> PlayEvent {
            PlayEvent(id: 1, quarter: 2, seconds: 4, offenseID: 3, down: 2, toGo: toGo, spot: spot, kind: kind, yards: 0)
        }
        let goal = snap(at: 98, toGo: 2)
        XCTAssertEqual(goal.filmSituation, "Q2 0:04 · 2 & Goal · Opponent 2")
        XCTAssertEqual(snap(at: 95, toGo: 2).downAndSpot, "2 & 2 · Opponent 5")
        XCTAssertEqual(snap(at: 88, toGo: 12).downAndSpot, "2 & Goal · Opponent 12")
        XCTAssertEqual(snap(at: 24, toGo: 3).downAndSpot, "2 & 3 · Own 24")
        XCTAssertEqual(snap(at: 50, toGo: 4).downAndSpot, "2 & 4 · Midfield")
        XCTAssertEqual(snap(at: 25, toGo: 10, kind: .kickoff).filmSituation, "Q2 0:04")
        var pickSix = snap(at: 42, toGo: 6, kind: .interception)
        pickSix.points = 6
        pickSix.scoringTeam = 4
        XCTAssertEqual(pickSix.filmSituation, "Q2 0:04")
        // Broadcast previews the down from the original offense's perspective.
        XCTAssertEqual(pickSix.downAndSpot, "2 & 6 · Own 42")
        let saved = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(goal))
        XCTAssertEqual(saved.filmSituation, goal.filmSituation)
    }
}
