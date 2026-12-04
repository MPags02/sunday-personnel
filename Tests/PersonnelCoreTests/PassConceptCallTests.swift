import XCTest
@testable import PersonnelCore

/// #325: the coordinator mixes his pass concepts by down, distance and clock, keeping his system as his main call.
final class PassConceptCallTests: XCTestCase {
    func testSharesFollowTheSituationAndFavorTheSystem() {
        for system in Attack.allCases {
            for situation in PassConceptCall.Situation.allCases {
                let shares = PassConceptCall.shares(system: system, in: situation)
                XCTAssertEqual(shares.reduce(0) { $0 + $1.1 }, 1, accuracy: 1e-9)
                XCTAssertTrue(shares.allSatisfy { $0.1 > 0 })
            }
            // In every situation a coordinator calls his own system more than one who runs another system does.
            for situation in PassConceptCall.Situation.allCases {
                let own = PassConceptCall.shares(system: system, in: situation).first { $0.0 == system }!.1
                for other in Attack.allCases where other != system {
                    XCTAssertGreaterThan(own, PassConceptCall.shares(system: other, in: situation).first { $0.0 == system }!.1)
                }
            }
            func share(_ attack: Attack, _ situation: PassConceptCall.Situation) -> Double {
                PassConceptCall.shares(system: system, in: situation).first { $0.0 == attack }!.1
            }
            // Play action and max protection shots belong to early downs; third and long and the two-minute drill
            // need dropback throws past the sticks.
            XCTAssertGreaterThan(share(.zone, .first), share(.zone, .thirdLong) * 4)
            XCTAssertGreaterThan(share(.protected, .first), share(.protected, .twoMinute) * 2)
            XCTAssertGreaterThan(share(.spread, .thirdLong), share(.spread, .first))
            XCTAssertGreaterThan(share(.quick, .thirdShort), share(.quick, .first))
        }
    }

    func testTheCallMatchesItsShares() {
        let shares = PassConceptCall.shares(system: .zone, in: .secondMid)
        var counts = [Attack: Int]()
        let n = 20_000
        for i in 0..<n {
            counts[PassConceptCall.call(system: .zone, in: .secondMid, draw: (Double(i) + 0.5) / Double(n)), default: 0] += 1
        }
        for (attack, share) in shares {
            XCTAssertEqual(Double(counts[attack, default: 0]) / Double(n), share, accuracy: 0.001)
        }
    }

    func testEveryClubMixesConceptsAndLeansOnItsSystem() throws {
        let clubs = Career(seed: 31_337).clubs
        var calls = [Int: [Attack: Int]]()
        var thirdLong = [Attack: Int](), firstDown = [Attack: Int]()
        for index in 0..<64 {
            let home = clubs[index % 32], away = clubs[(index + 7) % 32]
            var game = try FootballGame(home: home, away: away, seed: UInt64(81_001 + index))
            for event in game.finish().events where event.pass != nil && event.pressureResponse == nil && event.spot > 10 {
                guard let attack = event.attack else { continue }
                calls[event.offenseID, default: [:]][attack, default: 0] += 1
                if event.down == 1 { firstDown[attack, default: 0] += 1 }
                if event.down == 3 && event.toGo >= 8 { thirdLong[attack, default: 0] += 1 }
            }
        }
        XCTAssertEqual(calls.count, 32)
        var bySystem = [Attack: [Attack: Int]]()
        for club in clubs {
            let mix = try XCTUnwrap(calls[club.id])
            let total = mix.values.reduce(0, +)
            XCTAssertGreaterThanOrEqual(mix.count, 3, "club \(club.id)")
            XCTAssertLessThan(Double(mix[club.plan.offense, default: 0]) / Double(total), 0.8, "club \(club.id)")
            bySystem[club.plan.offense, default: [:]].merge(mix, uniquingKeysWith: +)
        }
        // Pooled over the clubs that run it, a system is its clubs' most common call.
        for (system, mix) in bySystem {
            XCTAssertEqual(mix.max { $0.value < $1.value }?.key, system)
        }
        func share(_ attack: Attack, _ counts: [Attack: Int]) -> Double {
            Double(counts[attack, default: 0]) / Double(counts.values.reduce(0, +))
        }
        XCTAssertGreaterThan(share(.zone, firstDown), share(.zone, thirdLong) * 3)
        XCTAssertGreaterThan(share(.spread, thirdLong), share(.spread, firstDown))
    }
}
