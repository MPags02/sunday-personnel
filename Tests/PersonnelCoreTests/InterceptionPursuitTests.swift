import Foundation
import XCTest
@testable import PersonnelCore

final class InterceptionPursuitTests: XCTestCase {
    func testFullGamesPreserveTheInterceptorAndNameOnlyAnActualOffensivePursuer() throws {
        let seed: UInt64 = 168817
        var career = Career(seed: seed)
        try career.acceptJob(career.openings[0])
        var short = 0, middle = 0, zero = 0, scores = 0, cleanFilm = 0
        for fixture in career.schedule.prefix(96) {
            let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
            let names = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id,$0.name) })
            var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
            let book = game.finish()
            var yards = [Int:Int](), touchdowns = [Int:Int](), stops = [Int:Int]()
            for (i, play) in book.events.enumerated() where play.kind == .interception {
                let who = try XCTUnwrap(play.defenderID), air = try XCTUnwrap(play.pass?.targetAirYards)
                let origin = min(100, 100 - play.spot - air)
                if origin <= 0 { XCTAssertNil(play.returnerID); continue }
                let run = try XCTUnwrap(play.interceptionRun), gain = try XCTUnwrap(play.returnYards)
                XCTAssertEqual(run.fieldedAt, origin)
                XCTAssertEqual(play.returnerID, who)
                XCTAssertTrue(play.defensiveUnit.contains(who))
                XCTAssertGreaterThanOrEqual(run.returnTenths, 0)
                yards[who, default: 0] += gain
                let defense = play.offenseID == home.id ? away.id : home.id
                if run.finish == .touchdown {
                    XCTAssertEqual(origin + gain, 100)
                    XCTAssertEqual(play.scoringTeam, defense)
                    XCTAssertGreaterThanOrEqual(play.points, 6)
                    XCTAssertNil(play.tackle)
                    touchdowns[who, default: 0] += 1
                    scores += 1
                } else if i + 1 < book.events.count {
                    let next = book.events[i+1]
                    if next.quarter == play.quarter {
                        XCTAssertEqual(next.offenseID, defense)
                        XCTAssertEqual(next.down, 1)
                        XCTAssertEqual(next.spot, origin + gain)
                    }
                }
                if run.finish == .tackled {
                    let stop = try XCTUnwrap(run.pursuerID)
                    XCTAssertTrue(play.offensiveUnit.contains(stop))
                    XCTAssertEqual(play.tackle?.playerID, stop)
                    let text = play.film(name: { names[$0] ?? "Unknown" }).chart
                    XCTAssertTrue(text.contains { $0.label == "Return tackle" && $0.value == names[stop] })
                    stops[stop, default: 0] += 1
                } else { XCTAssertNil(run.pursuerID) }
                if gain == 0 { zero += 1 }
                if (1...6).contains(gain) { short += 1 }
                if (14...19).contains(gain) && run.finish != .touchdown { middle += 1 }
                if cleanFilm == 0 {
                    let data = try JSONEncoder().encode(play)
                    XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: data), play)
                    var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String:Any])
                    obj.removeValue(forKey: "interceptionRun")
                    obj.removeValue(forKey: "tackle")
                    let old = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: obj))
                    XCTAssertNil(old.interceptionRun)
                    XCTAssertFalse(old.film(name: { names[$0] ?? "Unknown" }).chart.contains { $0.label == "Return tackle" })
                    cleanFilm += 1
                }
            }
            for (who, value) in yards {
                XCTAssertEqual(book.players[who]?.returnBreakdown?.interceptions.yards, value)
                XCTAssertEqual(book.players[who]?.returnBreakdown?.interceptions.touchdowns, touchdowns[who, default: 0])
            }
            for (who, value) in stops { XCTAssertGreaterThanOrEqual(book.players[who]?.recordedTackles?.solo ?? 0, value) }
        }
        XCTAssertGreaterThan(min(short,middle,zero,scores,cleanFilm), 0)
    }
}
