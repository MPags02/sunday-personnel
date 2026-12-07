import XCTest
@testable import PersonnelCore

final class OffensivePersonnelSituationTests: XCTestCase {
    func testPlayCallerChoosesTightEndsForTheSituationAndKeepsHisStyle() {
        var spread = StaffPlan(offense: .spread, defense: .disguise)
        var protected = StaffPlan(offense: .protected, defense: .disguise)
        func rate(_ plan: StaffPlan, quarter: Int = 1, seconds: Int = 700, margin: Int = 0,
                  down: Int = 1, distance: Int = 10, spot: Int = 40) -> Double {
            plan.twoTightEndRate(quarter: quarter, seconds: seconds, margin: margin, down: down, distance: distance, spot: spot)
        }
        for adaptation in [0.2, 0.8] {
            spread.adaptation = adaptation
            protected.adaptation = adaptation
            for plan in [spread, protected] {
                let usual = rate(plan)
                XCTAssertEqual(usual, plan.twoTightEndRate)
                XCTAssertLessThan(rate(plan, down: 3, distance: 10), rate(plan, down: 3, distance: 5))
                XCTAssertLessThan(rate(plan, down: 3, distance: 5), usual)
                XCTAssertLessThan(rate(plan, quarter: 4, seconds: 90, margin: -4), usual)
                XCTAssertLessThan(rate(plan, quarter: 2, seconds: 60, margin: 0), usual)
                XCTAssertGreaterThan(rate(plan, down: 3, distance: 1), usual)
                XCTAssertGreaterThan(rate(plan, down: 1, distance: 10, spot: 96), usual)
                // The goal line stays heavy in a two-minute drive.
                XCTAssertGreaterThan(rate(plan, quarter: 4, seconds: 30, margin: -4, down: 2, distance: 3, spot: 97), usual)
                XCTAssertGreaterThan(rate(plan, quarter: 4, seconds: 240, margin: 6, down: 1, distance: 10), usual)
                // Situations outside the clock and field cases keep the usual group.
                XCTAssertEqual(rate(plan, quarter: 4, seconds: 600, margin: 6, down: 2, distance: 6), usual)
                XCTAssertEqual(rate(plan, quarter: 3, seconds: 60, margin: -10, down: 2, distance: 8), usual)
            }
            // A protected offense still prefers heavier sets in every situation.
            for (down, distance, spot) in [(1, 10, 40), (3, 10, 40), (3, 5, 40), (3, 1, 40), (1, 10, 97)] {
                XCTAssertGreaterThan(rate(protected, down: down, distance: distance, spot: spot),
                                     rate(spread, down: down, distance: distance, spot: spot))
            }
        }
        // A more adaptable caller moves further from his usual group in both directions.
        spread.adaptation = 0.2
        let rigidLong = rate(spread, down: 3, distance: 10), rigidShort = rate(spread, down: 3, distance: 1)
        spread.adaptation = 0.8
        XCTAssertLessThan(rate(spread, down: 3, distance: 10), rigidLong)
        XCTAssertGreaterThan(rate(spread, down: 3, distance: 1), rigidShort)
    }

    func testGamesUseFewerTightEndsOnLongPassingDownsAndMoreInShortYardage() throws {
        let pairCount = 4, gamesPerPair = 240
        let clubs = Career(seed: 64511).clubs.filter { $0.depth(at: .te).filter { $0.weeksOut == 0 }.count >= 2 }
        guard clubs.count >= pairCount * 2 else {
            return XCTFail("The fixture needs teams that can field two healthy tight ends")
        }
        for attack in [Attack.spread, .protected] {
            var samples: [String: (heavy: Int, total: Int)] = [:]
            // Keep the original matchup and pool several rosters so one opponent's drive results do not set the rates.
            for pair in 0..<pairCount {
                var home = clubs[pair * 2], away = clubs[pair * 2 + 1]
                home.plan.offense = attack
                away.plan.offense = attack
                for game in 1...gamesPerPair {
                    let seed = UInt64(pair * gamesPerPair + game)
                    var match = try FootballGame(home: home, away: away, seed: seed)
                    for play in match.finish().events {
                        guard let personnel = play.personnel, play.quarter <= 4, play.spot < 95, play.offensiveUnit.count == 11,
                              play.kind != .kneel, play.spike != true else { continue }
                        let lateHalf = (play.quarter == 2 || play.quarter == 4) && play.seconds <= 300
                        let key: String
                        if play.down >= 3 && play.toGo >= 7 { key = "long" }
                        else if play.toGo <= 2 && !lateHalf { key = "short" }
                        else if play.down == 1 && play.toGo == 10 && !lateHalf { key = "first" }
                        else { continue }
                        samples[key, default: (0, 0)].total += 1
                        samples[key, default: (0, 0)].heavy += personnel.twoTightEnds ? 1 : 0
                    }
                }
            }
            func share(_ key: String) throws -> Double {
                let sample = try XCTUnwrap(samples[key])
                XCTAssertGreaterThan(sample.total, 60, "\(attack) \(key)")
                return Double(sample.heavy) / Double(sample.total)
            }
            let first = try share("first"), long = try share("long"), short = try share("short")
            let result = "\(attack) heavy personnel shares on first, long, and short downs: \(first), \(long), \(short)"
            XCTAssertLessThan(long, first - 0.08, result)
            XCTAssertGreaterThan(short, first + 0.08, result)
        }
    }
}
