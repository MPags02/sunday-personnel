import XCTest
@testable import PersonnelCore

/// Against the pressure man behind a blitz, a quarterback who reads it throws a vertical route that has beaten his
/// man on the win, leading the receiver (#312). Nothing changes against zone, and a covered route keeps its timing.
final class ManCoverageShotTests: XCTestCase {
    private func matchup(shell: Coverage) throws -> PassMatchup {
        let clubs = Career(seed: 51272).clubs
        let offense = clubs[0], defense = clubs[3]
        let corner = try XCTUnwrap(defense.depth(at: .cb).first)
        var look = PassMatchup(quarterback: try XCTUnwrap(offense.depth(at: .qb).first),
                               receiver: try XCTUnwrap(offense.depth(at: .wr).first),
                               outlet: try XCTUnwrap(offense.depth(at: .rb).first), protection: 70,
                               rush: 67, coverage: 72, attack: .spread, shell: shell)
        look.duties = CoverageDuties(short: corner, deep: corner, outlet: try XCTUnwrap(defense.depth(at: .lb).first))
        return look
    }

    func testOnlyARecognizedManLooksShortensTheShot() throws {
        let press = try matchup(shell: .press), zone = try matchup(shell: .disguise)
        let stacked = Passing.routeWindow(press.receiver, deep: false, timing: 0.5)
        var recognized = 0
        for seed in UInt64(1)...400 {
            XCTAssertEqual(ManCoverageShot.window(2.9, matchup: zone, depth: 25, seed: seed), 2.9)
            let short = ManCoverageShot.window(2.9, matchup: press, depth: 25, seed: seed)
            if ManCoverageShot.recognized(press, seed: seed) {
                recognized += 1
                XCTAssertLessThan(short, 2.9)
                XCTAssertGreaterThanOrEqual(short, stacked)
                // A longer throw is led farther.
                XCTAssertLessThanOrEqual(ManCoverageShot.window(2.9, matchup: press, depth: 40, seed: seed), short)
            } else {
                XCTAssertEqual(short, 2.9)
            }
        }
        XCTAssertGreaterThan(recognized, 80)
        XCTAssertLessThan(recognized, 320)
    }

    func testOnlyAnOpenVerticalRouteLeavesEarly() throws {
        let press = try matchup(shell: .press), zone = try matchup(shell: .disguise)
        let ordinaryDeep = Passing.routeWindow(press.receiver, deep: true, timing: 0)
        var early = 0
        for seed in UInt64(1)...6_000 {
            let base = Passing.resolve(zone, seed: seed)
            if base.lookedDeep { XCTAssertGreaterThanOrEqual(base.routeTime, ordinaryDeep - 1e-9) }
            let man = Passing.resolve(press, seed: seed)
            guard man.lookedDeep, man.routeTime < ordinaryDeep - 1e-9 else { continue }
            XCTAssertTrue(man.separated, "seed \(seed)")
            early += 1
        }
        XCTAssertGreaterThan(early, 20)
    }
}
