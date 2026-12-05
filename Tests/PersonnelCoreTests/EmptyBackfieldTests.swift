import XCTest
@testable import PersonnelCore

/// #420: empty sets, the back flexed out of the backfield before a called pass.
final class EmptyBackfieldTests: XCTestCase {
    func testEmptySetsLeanToThirdDownAndAwayFromALateLeadAndFollowTheSystem() {
        var plan = StaffPlan(offense: .spread, defense: .quarters)
        func rate(down: Int = 1, distance: Int = 10, quarter: Int = 1, seconds: Int = 700, margin: Int = 0) -> Double {
            plan.emptyRate(quarter: quarter, seconds: seconds, margin: margin, down: down, distance: distance, spot: 40)
        }
        let usual = rate()
        XCTAssertGreaterThan(rate(down: 3, distance: 9), usual)
        XCTAssertGreaterThan(rate(down: 3, distance: 9), rate(down: 3, distance: 5))
        XCTAssertLessThan(rate(quarter: 4, seconds: 200, margin: 7), usual)
        plan.offense = .protected
        XCTAssertLessThan(rate(), usual, "A max-protection system keeps its back in more often.")
        XCTAssertLessThan(EmptyBackfield.blitzLean, 1)
    }

    func testAnEmptySetLeavesNoBackToProtectAndDrawsFewerBlitzes() throws {
        let league = Career(seed: 64511)
        var home = league.clubs[3]
        let away = league.clubs[9]
        home.plan.offense = .spread
        var empty = 0, emptyBlitz = 0, other = 0, otherBlitz = 0
        for seed in UInt64(1)...24 {
            var game = try FootballGame(home: home, away: away, seed: seed)
            for play in game.finish().events where play.offenseID == home.id {
                guard let pass = play.pass, let personnel = play.personnel,
                      [.completion, .incompletion, .interception, .sack, .scramble].contains(play.kind) else { continue }
                if personnel.emptyBackfield == true {
                    empty += 1
                    let back = play.offensiveUnit[1]
                    XCTAssertNil(personnel.leadBackSlot)
                    XCTAssertNotEqual(pass.pickup?.playerID, back, "No back stays in from an empty set.")
                    if play.targetID == back, let alignment = pass.backReadAlignment { XCTAssertEqual(alignment, .slot) }
                    if pass.blitz != nil { emptyBlitz += 1 }
                } else {
                    other += 1
                    if pass.blitz != nil { otherBlitz += 1 }
                }
            }
        }
        XCTAssertGreaterThan(empty, 60)
        XCTAssertLessThan(Double(emptyBlitz) / Double(empty), Double(otherBlitz) / Double(other) + 0.02)
    }

    func testOlderGamebooksHaveNoEmptySets() throws {
        let personnel = try JSONDecoder().decode(ScrimmagePersonnel.self, from: Data(#"{"twoTightEnds":false,"nickel":true}"#.utf8))
        XCTAssertNil(personnel.emptyBackfield)
    }
}
