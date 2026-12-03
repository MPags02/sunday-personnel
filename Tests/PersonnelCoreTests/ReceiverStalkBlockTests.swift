import Foundation
import XCTest
@testable import PersonnelCore

final class ReceiverStalkBlockTests: XCTestCase {
    func testOrdinaryRunOnlyChartsAnOutsideReceiverWhoTookAwayAnEarlierPath() throws {
        let seed: UInt64 = 168817
        var career = Career(seed: seed)
        try career.acceptJob(career.openings[0])
        var delayed = 0, shed = 0, unchartedOrdinary = 0
        // A shed block is rare, so keep reading the opening season until both outcomes appear (at least 24 games).
        for (played, fixture) in career.schedule.enumerated() where played < 24 || delayed == 0 || shed == 0 {
            let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
            let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
            var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
            for play in game.finish().events {
                let name = { (id: Int) in people[id]!.name }
                let film = play.film(name: name)
                guard let read = play.runRead, let block = read.receiverBlock else {
                    if play.kind == .run, play.runRead != nil, play.receiverMotion == nil { unchartedOrdinary += 1 }
                    continue
                }
                XCTAssertNil(play.receiverMotion)
                XCTAssertNil(play.shortYardage)
                XCTAssertNil(play.readOption)
                XCTAssertEqual(people[play.carrierID!]!.position, .rb)
                let slot = try XCTUnwrap(play.offensiveUnit.firstIndex(of: block.receiverID))
                XCTAssertTrue(slot == 7 || slot == 8)
                XCTAssertEqual(play.defensiveUnit[slot], block.cornerID)
                XCTAssertEqual(people[block.receiverID]?.position, .wr)
                XCTAssertEqual(people[block.cornerID]?.position, .cb)
                let row = try XCTUnwrap(film.chart.first { $0.label == "Perimeter block" })
                XCTAssertTrue(row.value.contains(name(block.receiverID)) && row.value.contains(name(block.cornerID)))
                if read.firstContact?.defenderID == block.cornerID {
                    shed += 1
                    XCTAssertTrue(row.value.contains("shed"))
                } else {
                    delayed += 1
                    XCTAssertTrue(row.value.contains("delayed"))
                }
                let encoded = try JSONEncoder().encode(play)
                XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: encoded), play)
                var old = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
                var oldRead = try XCTUnwrap(old["runRead"] as? [String: Any])
                oldRead.removeValue(forKey: "receiverBlock")
                old["runRead"] = oldRead
                let legacy = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: old))
                XCTAssertNil(legacy.runRead?.receiverBlock)
                XCTAssertEqual(legacy.yards, play.yards)
                XCTAssertEqual(legacy.tackle, play.tackle)
                XCTAssertFalse(legacy.film(name: name).chart.contains { $0.label == "Perimeter block" })
            }
        }
        XCTAssertGreaterThan(delayed, 0)
        XCTAssertGreaterThan(shed, 0)
        XCTAssertGreaterThan(unchartedOrdinary, delayed + shed)
    }
}
