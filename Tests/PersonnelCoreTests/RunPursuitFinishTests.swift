import XCTest
@testable import PersonnelCore

final class RunPursuitFinishTests: XCTestCase {
    func testAnEmergencyLinebackerFinishesFromBehindWhileTheRolledSafetyKeepsHisFit() throws {
        let clubs = Career(seed: 10862).clubs
        var thin = clubs[3]
        thin.players.removeAll { $0.position == .lb }
        let group = Formation(attackers: try AvailableRoster(clubs[19]), defenders: try AvailableRoster(thin),
                              nickel: true, heavy: false, targetDraw: 0.4, leftEdge: true,
                              offensiveWear: [:], defensiveWear: [:])
        let box = Set(group.defense[4...5].map(\.id))
        var random = RandomSource(seed: 12)
        let fit = RunFitArrival(in: group, track: .inside, space: 0.7, safetyDown: false, scraping: nil,
                                draw: &random)
        XCTAssertTrue(box.contains(fit.defender.id))
        XCTAssertTrue(fit.linebackerAssignment)
        XCTAssertNotEqual(fit.defender.id, group.defense[9].id)
        XCTAssertNotEqual(fit.defender.position, .lb)
        let samples = (0..<50).map { seed in
            fit.travelInPursuit(at: fit.fitDepth + 2, ordinary: 0.1, runner: group.back,
                                tired: 0, pressed: false, seed: UInt64(seed))
        }
        XCTAssertGreaterThan(samples.max() ?? 0, 1)
        var rolledSafetyFits = 0
        for seed in UInt64(0)..<100 {
            var alignment = RandomSource(seed: seed)
            let rolled = RunFitArrival(in: group, track: .outside, space: 0.7, safetyDown: true,
                                       scraping: nil, draw: &alignment)
            guard rolled.defender.id == group.defense[9].id else { continue }
            rolledSafetyFits += 1
            XCTAssertFalse(rolled.linebackerAssignment)
            XCTAssertEqual(rolled.travelInPursuit(at: rolled.fitDepth + 2, ordinary: 0.1,
                                                  runner: group.back, tired: 0, pressed: false, seed: seed), 0.1)
        }
        XCTAssertGreaterThan(rolledSafetyFits, 0)
    }

    func testChasingTheBackCarriesTheWrapPastTheOriginalAlignment() throws {
        let clubs = Career(seed: 10862).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[19]), defenders: try AvailableRoster(clubs[3]),
                              nickel: true, heavy: false, targetDraw: 0.4, leftEdge: true,
                              offensiveWear: [:], defensiveWear: [:])
        var alignment = RandomSource(seed: 12)
        let fit = RunFitArrival(in: group, track: .outside, space: 0.7, safetyDown: false, scraping: nil,
                                draw: &alignment)
        XCTAssertEqual(fit.defender.position, .lb)
        var slower = group.back, faster = group.back
        slower.skills.speed = 55
        faster.skills.speed = 90
        var stronger = faster
        stronger.skills.power = 95
        faster.skills.power = 60
        var slowTravel = 0.0, fastTravel = 0.0, tiredTravel = 0.0, strongTravel = 0.0
        slower.skills.power = faster.skills.power
        for seed in UInt64(0)..<240 {
            func advance(_ runner: Athlete, at depth: Double, tired: Double = 0, prior: Double = 0.3) -> Double {
                fit.travelInPursuit(at: depth, ordinary: prior, runner: runner, tired: tired,
                                    pressed: false, seed: seed)
            }
            XCTAssertEqual(advance(faster, at: fit.fitDepth - 2), 0.3)
            XCTAssertEqual(advance(faster, at: fit.fitDepth), 0.3)
            let full = fit.fitDepth + 1.5
            let travel = advance(faster, at: full)
            XCTAssertGreaterThanOrEqual(travel, 0)
            XCTAssertEqual(advance(faster, at: full, prior: 4), travel, accuracy: 0.000001)
            slowTravel += advance(slower, at: full)
            tiredTravel += advance(faster, at: full, tired: 1)
            strongTravel += advance(stronger, at: full)
            fastTravel += travel
        }
        XCTAssertGreaterThan(fastTravel, slowTravel)
        XCTAssertGreaterThan(fastTravel, tiredTravel)
        XCTAssertGreaterThan(strongTravel, fastTravel)
    }
}
