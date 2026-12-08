import XCTest
@testable import PersonnelCore

final class ProtectionAimTests: XCTestCase {
    /// A wider gap between the two edge threats turns the protection more often, and never every time.
    func testAWiderGapTurnsTheProtectionMoreOften() {
        XCTAssertEqual(Formation.protectionAim(gap: 0), 0)
        XCTAssertLessThan(Formation.protectionAim(gap: 3), Formation.protectionAim(gap: 9))
        XCTAssertEqual(Formation.protectionAim(gap: 40), 0.9)
    }

    /// On called dropbacks the charted near side, where the back's chip and the guard's slide go, is the more
    /// dangerous of the two tackle-and-edge matchups well over half the time (#569).
    func testTheHelpSideFollowsTheBiggerEdgeThreat() throws {
        let clubs = Career(seed: 64513).clubs
        var near = 0, charted = 0, clear = 0, clearNear = 0
        for fixture in 0..<24 {
            let home = fixture % 32, away = (home + 1 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 569_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, _ in
                guard let far = matchup.farEdge, let front = matchup.rushPersonnel else { return }
                // The clubs here have no weekly read of each other, so the offense sees both edges exactly. Compare
                // the two duels before any twist or install penalty changes the near side's numbers.
                let nearGap = front.edge.skills.edgeRush - (matchup.throwingLane?.edge.blocker.skills.edgeProtection(
                    width: front.edge.style.vertical, speedAdvantage: front.edge.skills.speed - front.edge.skills.power) ?? .infinity)
                let farGap = far.rusher.skills.edgeRush - far.blocker.skills.edgeProtection(
                    width: far.rusher.style.vertical, speedAdvantage: far.rusher.skills.speed - far.rusher.skills.power)
                guard nearGap.isFinite, nearGap != farGap else { return }
                charted += 1
                if nearGap > farGap { near += 1 }
                if abs(nearGap - farGap) >= 12 {
                    clear += 1
                    if nearGap > farGap { clearNear += 1 }
                }
            }
            _ = game.finish()
        }
        XCTAssertGreaterThan(charted, 1_000)
        XCTAssertGreaterThan(Double(near) / Double(charted), 0.62)
        XCTAssertGreaterThan(clear, 100)
        XCTAssertGreaterThan(Double(clearNear) / Double(clear), 0.85)
    }
}
