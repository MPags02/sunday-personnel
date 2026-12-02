import XCTest
@testable import PersonnelCore

/// A veteran's fringe standing for retirement comes from the public read of him, never his true overall.
final class RetirementStandingTests: XCTestCase {
    func testFringeTermFollowsTheStandingAndNotTheTrueOverall() throws {
        let game = Career(seed: 622)
        var veteran = try XCTUnwrap(game.clubs[2].depth(at: .lb).first)
        veteran.age = 31
        for level in [50.0, 60.0, 75.0] {
            var player = veteran
            player.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
            // The same standing gives the same chance whatever his true overall.
            XCTAssertEqual(DevelopmentWork.retirementChance(player, shareAway: 1, standing: 48),
                           DevelopmentWork.retirementChance(veteran, shareAway: 1, standing: 48), accuracy: 1e-12)
            XCTAssertEqual(DevelopmentWork.retirementChance(player, shareAway: 1, standing: 70),
                           DevelopmentWork.retirementChance(veteran, shareAway: 1, standing: 70), accuracy: 1e-12)
        }
        XCTAssertGreaterThan(DevelopmentWork.retirementChance(veteran, shareAway: 1, standing: 48),
                             DevelopmentWork.retirementChance(veteran, shareAway: 1, standing: 70))
        var young = veteran
        young.age = 26
        XCTAssertEqual(DevelopmentWork.retirementChance(young, shareAway: 1, standing: 40),
                       DevelopmentWork.retirementChance(young, shareAway: 1, standing: 80), "The fringe term starts after 27.")
    }
}
