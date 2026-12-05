import XCTest
@testable import PersonnelCore

final class PassExpectationTests: XCTestCase {
    func testTheDefenseLeansTowardThePassAsTheDownAndDistanceDemandIt() {
        XCTAssertEqual(PassExpectation.rate(down: 1, distance: 10), 0.49, accuracy: 0.001)
        XCTAssertLessThan(PassExpectation.rate(down: 3, distance: 1), PassExpectation.rate(down: 1, distance: 10))
        XCTAssertGreaterThan(PassExpectation.rate(down: 3, distance: 4), 0.85)
        XCTAssertGreaterThan(PassExpectation.rate(down: 2, distance: 8), PassExpectation.rate(down: 2, distance: 3))
        XCTAssertEqual(PassExpectation.lean(nil), 0)
    }

    func testTheCoverageSquatFadesWhenTheSticksAreFarAway() {
        let thirdAndFour = PassExpectation.coverageLean(PassExpectation.rate(down: 3, distance: 4), distance: 4)
        let thirdAndEight = PassExpectation.coverageLean(PassExpectation.rate(down: 3, distance: 8), distance: 8)
        let thirdAndFifteen = PassExpectation.coverageLean(PassExpectation.rate(down: 3, distance: 15), distance: 15)
        XCTAssertGreaterThan(thirdAndFour, 0.2)
        XCTAssertLessThan(thirdAndEight, PassExpectation.lean(PassExpectation.rate(down: 3, distance: 8)))
        XCTAssertEqual(thirdAndFifteen, 0)
        // Leaning toward the run is not faded: first and ten still loosens the coverage.
        let firstAndTen = PassExpectation.rate(down: 1, distance: 10)
        XCTAssertEqual(PassExpectation.coverageLean(firstAndTen, distance: 10), PassExpectation.lean(firstAndTen))
        XCTAssertLessThan(PassExpectation.lean(firstAndTen), 0)
    }

    func testCoverageAndRushPlayTheSameThrowHarderWhenThePassIsExpected() throws {
        let clubs = Career(seed: 64511).clubs
        var matchups: [(PassMatchup, UInt64)] = []
        for i in 0..<12 {
            var game = try FootballGame(home: clubs[i], away: clubs[(i + 5) % clubs.count], seed: UInt64(5200 + i))
            game.observePass = { _, _, matchup, ball in matchups.append((matchup, ball)) }
            _ = game.finish()
        }
        func tally(_ expectation: Double) -> (completions: Int, sacks: Int) {
            var completions = 0, sacks = 0
            for (matchup, ball) in matchups where matchup.screen == nil {
                var trial = matchup
                trial.passExpectation = expectation
                let result = Passing.resolve(trial, seed: ball).result
                if result == .caught { completions += 1 }
                if result == .sacked { sacks += 1 }
            }
            return (completions, sacks)
        }
        let runDown = tally(0.25), firstAndTen = tally(0.5), thirdAndMedium = tally(0.9)
        XCTAssertGreaterThan(matchups.count, 400)
        XCTAssertLessThan(thirdAndMedium.completions, firstAndTen.completions)
        XCTAssertLessThan(firstAndTen.completions, runDown.completions)
        XCTAssertGreaterThan(thirdAndMedium.sacks, firstAndTen.sacks)
    }
}
