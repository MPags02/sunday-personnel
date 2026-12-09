import XCTest
@testable import PersonnelCore

final class PersonalFoulTests: XCTestCase {
    func testTheYardsAreHalfTheDistanceNearEitherGoalLine() {
        XCTAssertEqual(PersonalFoul.enforced(from: 40, onDefense: true), 15)
        XCTAssertEqual(PersonalFoul.enforced(from: 92, onDefense: true), 4)
        XCTAssertEqual(PersonalFoul.enforced(from: 40, onDefense: false), 15)
        XCTAssertEqual(PersonalFoul.enforced(from: 9, onDefense: false), 4)
    }

    func testAFoulAfterThePlayKeepsItsResultAndMovesTheNextSnap() throws {
        let teams = Career(seed: 338_338).clubs
        var defensive = 0, offensive = 0, movedChains = 0
        for seed in UInt64(1)...400 where defensive < 12 || offensive < 4 || movedChains < 3 {
            let home = teams[Int(seed) % 16], away = teams[16 + Int(seed) % 16]
            var game = try FootballGame(home: home, away: away, seed: seed)
            let plays = game.finish().events
            for (index, play) in plays.enumerated() {
                guard let foul = play.personalFoul else { continue }
                XCTAssertTrue([.run, .completion, .scramble, .sack].contains(play.kind))
                XCTAssertNil(play.contactFumble)
                XCTAssertEqual(play.points, 0)
                XCTAssertTrue((1...15).contains(foul.yards) || foul.yards == 0)
                XCTAssertTrue((foul.onDefense ? play.defensiveUnit : play.offensiveUnit).contains(foul.playerID))
                let end = play.spot + play.yards
                let foulingClub = foul.onDefense == (play.offenseID == home.id) ? away.id : home.id
                XCTAssertEqual(BoxStat.penalties.contribution(play, for: foulingClub), 1)
                XCTAssertNil(BoxStat.penalties.contribution(play, for: foulingClub == home.id ? away.id : home.id))
                if foul.onDefense {
                    defensive += 1
                    XCTAssertTrue(play.firstDown)
                    XCTAssertEqual(foul.gaveFirstDown == true, end < play.spot + play.toGo)
                    if foul.gaveFirstDown == true { movedChains += 1 }
                } else {
                    offensive += 1
                    XCTAssertNil(foul.gaveFirstDown)
                }
                // The next snap from scrimmage in the same half starts where the yards left the ball.
                guard let next = plays[(index + 1)...].first, next.quarter == play.quarter,
                      ![.kickoff].contains(next.kind) else { continue }
                if next.offenseID == play.offenseID {
                    XCTAssertEqual(next.spot, foul.onDefense ? end + foul.yards : end - foul.yards)
                    if foul.onDefense || play.firstDown { XCTAssertEqual(next.down, 1) }
                    else { XCTAssertEqual(next.down, play.down + 1) }
                } else {
                    // An offensive foul on a failed fourth down is marked off against the team that lost the ball.
                    XCTAssertFalse(foul.onDefense)
                    XCTAssertEqual(next.spot, 100 - (end - foul.yards))
                }
            }
        }
        XCTAssertGreaterThanOrEqual(defensive, 12)
        XCTAssertGreaterThanOrEqual(offensive, 4)
        XCTAssertGreaterThanOrEqual(movedChains, 3)
    }

    func testAnOlderPlayWithoutTheFieldStillLoads() throws {
        let teams = Career(seed: 338_339).clubs
        var game = try FootballGame(home: teams[0], away: teams[1], seed: 7)
        let play = try XCTUnwrap(game.finish().events.first { $0.kind == .run && $0.personalFoul == nil })
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(play)) as? [String: Any])
        object.removeValue(forKey: "personalFoul")
        let loaded = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(loaded.personalFoul)
        XCTAssertEqual(loaded, play)
    }
}
