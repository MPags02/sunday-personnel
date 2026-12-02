import XCTest
@testable import PersonnelCore

/// A young free agent weighs a practice job by the public read of him, never by his true overall.
final class PracticePayReadTests: XCTestCase {
    func testPracticeJobFollowsThePublicReadOfThePlayer() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        let club = (user + 2) % game.clubs.count
        let young = try XCTUnwrap(game.market?.freeAgents.filter { $0.age <= 25 }.prefix(12)).map { $0 }
        XCTAssertGreaterThanOrEqual(young.count, 6)
        func accepts(_ player: Athlete, standing: Int) -> Bool {
            guard standing < 77 else { return false }
            if standing < 65 { return true }
            let patience = PlayerPreferences(player).ambition
            return game.evaluation(of: player, for: club).estimate <= Int(2_000 + (1 - patience) * 1_000)
        }
        var checked = 0, truthDiffers = 0
        for original in young {
            for level in stride(from: 56.0, through: 86.0, by: 1.0) {
                var player = original
                player.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
                let read = game.overallRead(of: player, by: nil)
                let expected = accepts(player, standing: read)
                XCTAssertEqual(game.acceptsPracticePay(player, club: club), expected, "\(player.id) level \(level)")
                if accepts(player, standing: player.grade) != expected { truthDiffers += 1 }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 150)
        XCTAssertGreaterThan(truthDiffers, 5, "The true overall would change some of these answers.")
    }
}
