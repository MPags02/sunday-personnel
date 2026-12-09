import XCTest
@testable import PersonnelCore

final class EndZoneThrowTests: XCTestCase {
    /// From the 5 to the 14, NFL passers complete about 69% of throws caught short of the goal line
    /// and about a third of throws into the end zone (#593).
    func testTheEndLineMakesAThrowIntoTheEndZoneMuchHarderThanOneShortOfIt() throws {
        let clubs = Career(seed: 593_593).clubs
        var endZone = (throws: 0, caught: 0), short = (throws: 0, caught: 0)
        for index in 0..<520 {
            var game = try FootballGame(home: clubs[index % 32], away: clubs[(index + 13) % 32], seed: UInt64(59_300 + index))
            for play in game.finish().events where [.completion, .incompletion, .interception].contains(play.kind) {
                let toGoal = 100 - play.spot
                guard (5...14).contains(toGoal), play.spike != true, let air = play.pass?.targetAirYards else { continue }
                if air >= toGoal {
                    endZone.throws += 1
                    if play.kind == .completion { endZone.caught += 1 }
                } else {
                    short.throws += 1
                    if play.kind == .completion { short.caught += 1 }
                }
            }
        }
        XCTAssertGreaterThan(endZone.throws, 500)
        XCTAssertGreaterThan(short.throws, 1_000)
        let inEndZone = Double(endZone.caught) / Double(endZone.throws), shortOfIt = Double(short.caught) / Double(short.throws)
        XCTAssertGreaterThan(shortOfIt - inEndZone, 0.26)
        // Still a throw worth making: the NFL completes about a third of them.
        XCTAssertGreaterThan(inEndZone, 0.25)
    }
}
