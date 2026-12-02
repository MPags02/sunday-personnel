import XCTest
@testable import PersonnelCore

final class TacklePressureReferenceTests: XCTestCase {
    func testTacklesMatchTheFirstPressureReferenceOnComparableCalls() throws {
        let league = Career(seed: 63047)
        var positions: [Int: Position] = [:]
        for club in league.clubs { for player in club.players { positions[player.id] = player.position } }
        var totals: [Position: (sets: Int, first: Int, expected: Double)] = [:]
        for fixture in league.schedule where fixture.week <= 18 {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: 63047 &* 1000 &+ UInt64(fixture.id))
            for (id, line) in game.finish().players {
                guard let position = positions[id], let reference = line.film?.blockingReference else { continue }
                let sum = totals[position] ?? (0, 0, 0)
                totals[position] = (sum.sets + reference.sets, sum.first + reference.pressures, sum.expected + reference.expected)
            }
        }
        for position in [Position.ot, .og, .c] {
            let total = try XCTUnwrap(totals[position])
            XCTAssertGreaterThan(total.sets, 5_000)
            // The staff benchmark is the league rate on the same calls, so the league as a whole meets it.
            XCTAssertEqual(Double(total.first) / total.expected, 1, accuracy: 0.08, "\(position)")
        }
    }
}
