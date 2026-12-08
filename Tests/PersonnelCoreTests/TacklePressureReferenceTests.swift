import XCTest
@testable import PersonnelCore

final class TacklePressureReferenceTests: XCTestCase {
    func testTacklesMatchTheFirstPressureReferenceOnComparableCalls() throws {
        var totals: [Position: (sets: Int, first: Int, expected: Double)] = [:]
        // A center sees about 5,000 comparable sets a season. On two seasons a small engine change moved
        // his rate from 0.94 to 0.90 of the benchmark, and at 20,000 sets a tackle's rate still moved by a
        // hundredth with unrelated engine changes. Play leagues until every line position has 50,000.
        for seed in UInt64(63047)...63062 {
            if let fewest = [Position.ot, .og, .c].map({ totals[$0]?.sets ?? 0 }).min(), fewest > 50_000 { break }
            let league = Career(seed: seed)
            var positions: [Int: Position] = [:]
            for club in league.clubs { for player in club.players { positions[player.id] = player.position } }
            for fixture in league.schedule where fixture.week <= 18 {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: seed &* 1000 &+ UInt64(fixture.id))
                for (id, line) in game.finish().players {
                    guard let position = positions[id], let reference = line.film?.blockingReference else { continue }
                    let sum = totals[position] ?? (0, 0, 0)
                    totals[position] = (sum.sets + reference.sets, sum.first + reference.pressures, sum.expected + reference.expected)
                }
            }
        }
        for position in [Position.ot, .og, .c] {
            let total = try XCTUnwrap(totals[position])
            XCTAssertGreaterThan(total.sets, 20_000)
            // The staff benchmark is the league rate on the same calls, so the league as a whole meets it.
            XCTAssertEqual(Double(total.first) / total.expected, 1, accuracy: 0.08, "\(position)")
        }
    }

    /// Film filed before #471 summed whole rates per 100. It loads with the expectation it was saved with, and a
    /// season that straddles the change adds the new per-1000 rates to it.
    func testFilmFiledBeforeFinerTablesKeepsItsSavedExpectation() throws {
        let old = Data(#"{"sets":3,"pressures":1,"expectedHundredths":27}"#.utf8)
        let legacy = try JSONDecoder().decode(PressureReference.self, from: old)
        XCTAssertEqual(legacy.sets, 3)
        XCTAssertEqual(legacy.expected, 0.27, accuracy: 1e-9)
        let fresh = PressureReference(deep: false, helped: false, manPressure: false, pressured: false, lane: .interior)
        XCTAssertEqual(fresh.expected, 0.082, accuracy: 1e-9)
        let straddling = legacy.combined(with: fresh)
        XCTAssertEqual(straddling.sets, 4)
        XCTAssertEqual(straddling.expected, 0.352, accuracy: 1e-9)
        let reloaded = try JSONDecoder().decode(PressureReference.self, from: JSONEncoder().encode(straddling))
        XCTAssertEqual(reloaded, straddling)
        XCTAssertEqual(try JSONDecoder().decode(PressureReference.self, from: JSONEncoder().encode(legacy)), legacy)
    }
}
