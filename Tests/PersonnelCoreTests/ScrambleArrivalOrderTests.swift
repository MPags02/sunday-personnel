import XCTest
@testable import PersonnelCore

final class ScrambleArrivalOrderTests: XCTestCase {
    func testAnEarlierSafetyCanFinishOrMissBeforeTheUnderneathDefenderArrives() throws {
        let league = Career(seed: 616121)
        let offense = league.clubs[23], defense = league.clubs[28]
        let qb = try XCTUnwrap(offense.depth(at: .qb).first)
        let receiver = try XCTUnwrap(offense.depth(at: .wr).first)
        let outlet = try XCTUnwrap(offense.depth(at: .te).first)
        let underneath = try XCTUnwrap(defense.depth(at: .lb).first)
        let corner = try XCTUnwrap(defense.depth(at: .cb).first)
        let safety = try XCTUnwrap(defense.depth(at: .s).first)
        var match = PassMatchup(quarterback: qb, receiver: receiver, outlet: outlet, protection: 74,
            rush: 68, coverage: 75, attack: .spread, shell: .quarters, yardsToGoal: 6, holdsOutlet: false)
        match.duties = CoverageDuties(short: corner, deep: corner, outlet: underneath)
        match.outletAlignment = .outside
        match.scrambleSide = ScrambleCoverageSide(receiverIDs: [], safetyID: safety.id, backfieldID: -1)
        let lane = QuarterbackEscape(interiorFirst: false, edge: 4.8, inside: 6.3, extra: .infinity,
                                     pressure: 3.1, matchup: match, firstRusher: nil)
        let situation = ScrambleSituation(down: 2, distance: 6, mustKeepGoing: false)
        var wins = 0, missed = 0, scoredThrough = 0, laterMarkers = 0
        for number in 0..<2048 {
            let seed = UInt64(number)
            var draw = RandomSource(seed: seed ^ 0x2c1d9aa97d438a33)
            _ = draw.unit()
            guard draw.unit() >= chance(0.28 + (qb.skills.speed - underneath.skills.speed) * 0.005) else { continue }
            let pursuit = try XCTUnwrap(GoalLineScramblePursuit(matchup: match, lane: .interior, qbDepth: 5.5,
                firstRead: corner, firstDeep: false, cover: underneath, safety: safety, seed: seed))
            var formerFirst: Int?
            let old = lane.gain(qb: qb, cover: underneath, safety: nil, shell: .quarters, distanceToGoal: 6,
                situation: situation, goalPursuit: pursuit, seed: seed, onFirstTackle: { formerFirst = $0 })
            var first: Int?
            let now = lane.gain(qb: qb, cover: underneath, safety: safety, shell: .quarters, distanceToGoal: 6,
                situation: situation, goalPursuit: pursuit, seed: seed, onFirstTackle: { first = $0 })
            if let earlier = pursuit.high, earlier < old.yards {
                if now.tackler == safety.id {
                    XCTAssertEqual(now.yards, earlier)
                    XCTAssertNil(first)
                    XCTAssertFalse(now.slid)
                    wins += 1
                } else if now.yards == old.yards {
                    XCTAssertNil(now.tackler)
                    XCTAssertEqual(first, formerFirst)
                    if now.yards == 6 { scoredThrough += 1 }
                    missed += 1
                } else {
                    XCTAssertTrue(now.slid)
                    XCTAssertNil(first)
                    XCTAssertNil(now.tackler)
                }
            } else {
                XCTAssertEqual(now.yards, old.yards)
                XCTAssertEqual(first, formerFirst)
                XCTAssertNil(now.tackler)
                laterMarkers += 1
            }
        }
        XCTAssertGreaterThan(wins, 0)
        XCTAssertGreaterThan(missed, 0)
        XCTAssertGreaterThan(scoredThrough, 0)
        XCTAssertGreaterThan(laterMarkers, 0)
    }
}
