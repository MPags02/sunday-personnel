import XCTest
@testable import PersonnelCore

final class FourthDownWhistleTests: XCTestCase {
    func testRareFourthDownChoicesCanBeSnappedOrFlaggedWithTheUsualFoulRate() {
        var random = RandomSource(seed: 7286)
        var flags = 0, choices = 0, choiceFlags = 0
        for _ in 0..<40_000 {
            let choice = random.unit(), state = random.state
            for down in 1...3 {
                XCTAssertEqual(FootballGame.preSnapFoul(down: down, decisionDraw: choice, randomState: state),
                               choice < 0.035)
            }
            let foul = FootballGame.preSnapFoul(down: 4, decisionDraw: choice, randomState: state)
            if foul { flags += 1 }
            if choice < 0.025 {
                choices += 1
                if foul { choiceFlags += 1 }
            }
        }
        XCTAssertTrue((0.030...0.040).contains(Double(flags) / 40_000))
        XCTAssertGreaterThan(choiceFlags, 0)
        XCTAssertGreaterThan(choices - choiceFlags, 900)
        XCTAssertLessThan(Double(choiceFlags) / Double(choices), 0.07)
    }

    func testAConservativeStaffGetsALegalFourthDownSnap() throws {
        let career = Career(seed: 78450)
        var home = career.clubs[7], away = career.clubs[19]
        home.plan.fourthDownWillingness = 0.025
        away.plan.fourthDownWillingness = 0.025
        for seed in 1...500 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed))
            for p in game.finish().events where p.quarter <= 3 && (40..<50).contains(p.spot)
                && p.down == 4 && (1...2).contains(p.toGo) && (p.quarter != 2 || p.seconds > 8) {
                if p.pass != nil || p.kind == .run {
                    XCTAssertEqual(p.offensiveUnit.count, 11)
                    XCTAssertEqual(p.defensiveUnit.count, 11)
                    return
                }
            }
        }
        XCTFail("Neither staff took a legal short fourth-down snap in its own half.")
    }
}
