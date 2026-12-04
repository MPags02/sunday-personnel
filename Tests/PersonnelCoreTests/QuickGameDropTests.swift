import XCTest
@testable import PersonnelCore

final class QuickGameDropTests: XCTestCase {
    private func athlete(_ id: Int, _ position: Position) -> Athlete {
        let skills = Skills(power: 70, speed: 66, technique: 70, awareness: 64, hands: 70, stamina: 75)
        return Athlete(id: id, name: "Player \(id)", position: position, age: 25, skills: skills,
                       style: Tendencies(vertical: 0.5, risk: 0.4, patience: 0.7))
    }

    func testAThreeStepDropSetsNoDeeperThanAThreeStepSet() {
        for release in [1.4, 2.0, 2.6] {
            for seed in UInt64(0)..<512 {
                let usual = ThrowGeometry.pocket(airYards: 6, alignment: .outside, releaseTime: release, seed: seed)
                let quick = ThrowGeometry.pocket(airYards: 6, alignment: .outside, releaseTime: release, seed: seed, threeStep: true)
                XCTAssertEqual(quick.depthBehindLine, min(usual.depthBehindLine, 5), "seed \(seed)")
                XCTAssertEqual(quick.lateralDistance, usual.lateralDistance, "seed \(seed)")
            }
        }
    }

    func testAQuickRouteIsTimedToTheShorterDrop() {
        let qb = athlete(1, .qb)
        for window in stride(from: 1.2, through: 2.4, by: 0.1) {
            let usualSet = ThrowGeometry.usualSet(releaseTime: Passing.releaseTime(qb, window: window))
            let saved = 0.14 * max(0, usualSet - 5)
            XCTAssertEqual(ThrowGeometry.threeStepWindow(window, quarterback: qb), window - saved, accuracy: 1e-9)
            XCTAssertGreaterThan(saved, 0)
        }
    }

    func testQuickGameGetsTheUnderneathBallOutSoonerFromAShallowerSet() throws {
        let qb = athlete(1, .qb), wr = athlete(2, .wr), back = athlete(3, .rb)
        func matchup(_ attack: Attack) -> PassMatchup {
            PassMatchup(quarterback: qb, receiver: wr, outlet: back, protection: 60, rush: 80,
                        coverage: 72, attack: attack, shell: .disguise)
        }
        var compared = 0, sooner = 0, quickSacks = 0, usualSacks = 0
        var quickDepth: [Double] = [], usualDepth: [Double] = []
        for seed in UInt64(0)..<4_096 {
            let quick = Passing.resolve(matchup(.quick), seed: seed)
            let usual = Passing.resolve(matchup(.spread), seed: seed)
            if quick.result == .sacked { quickSacks += 1 }
            if usual.result == .sacked { usualSacks += 1 }
            guard !quick.lookedDeep, !usual.lookedDeep else { continue }
            compared += 1
            // The shorter drop saves its time unless the route itself has not reached its break yet.
            XCTAssertGreaterThanOrEqual(quick.routeTime, ThrowGeometry.threeStepWindow(usual.routeTime, quarterback: qb) - 1e-9, "seed \(seed)")
            XCTAssertLessThanOrEqual(quick.routeTime, usual.routeTime, "seed \(seed)")
            if quick.routeTime < usual.routeTime { sooner += 1 }
            if let depth = quick.sackDepth { quickDepth.append(depth) }
            if let depth = usual.sackDepth { usualDepth.append(depth) }
        }
        XCTAssertGreaterThan(compared, 1_000)
        XCTAssertGreaterThan(sooner, compared / 2)
        // From the shallower set he goes down closer to the line.
        XCTAssertGreaterThan(quickDepth.count, 50)
        XCTAssertLessThan(quickDepth.reduce(0, +) / Double(quickDepth.count) + 1,
                          usualDepth.reduce(0, +) / Double(max(1, usualDepth.count)))
        XCTAssertLessThan(quickSacks, usualSacks)
    }
}
