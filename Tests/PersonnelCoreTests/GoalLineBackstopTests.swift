import XCTest
@testable import PersonnelCore

/// #580: with his own goal line behind him, a passer does not drift or circle back into his end zone.
final class GoalLineBackstopTests: XCTestCase {
    private let qb = Career(seed: 64513).clubs[0].depth(at: .qb)[0]

    private func pocket(set: Double, interiorFirst: Bool, saw: Bool, ownGoal: Int?, seed: UInt64) -> PocketMovement {
        PocketMovement(setDepth: set, release: 2.6, pressure: 2.4, interiorFirst: interiorFirst, sawPressure: saw,
                       quarterback: qb, seed: seed, ownGoal: ownGoal)
    }

    func testAPasserWhoIsNotPushedStaysInFrontOfHisGoalLine() {
        var checked = 0
        for ownGoal in 7...10 {
            let set = ThrowGeometry.backedUpSet(ownGoal: ownGoal)
            for seed in UInt64(1)...60 {
                let free = pocket(set: set, interiorFirst: false, saw: seed % 2 == 0, ownGoal: nil, seed: seed)
                let backed = pocket(set: set, interiorFirst: false, saw: seed % 2 == 0, ownGoal: ownGoal, seed: seed)
                for step in 0...50 {
                    let time = Double(step) * 0.1
                    XCTAssertLessThan(backed.depth(at: time), Double(ownGoal))
                    XCTAssertLessThanOrEqual(backed.depth(at: time), free.depth(at: time))
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testAPushUpTheMiddleStillCarriesHimBackMoreSlowly() {
        var deeper = 0, slowed = 0
        for seed in UInt64(1)...60 {
            let free = pocket(set: 6, interiorFirst: true, saw: false, ownGoal: nil, seed: seed)
            let backed = pocket(set: 6, interiorFirst: true, saw: false, ownGoal: 8, seed: seed)
            let late = 5.0
            XCTAssertLessThanOrEqual(backed.depth(at: late), free.depth(at: late))
            if backed.depth(at: late) > 7 { deeper += 1 }
            if backed.depth(at: late) < free.depth(at: late) { slowed += 1 }
        }
        XCTAssertGreaterThan(deeper, 0, "a collapsing pocket can still move him past the backstop")
        XCTAssertGreaterThan(slowed, 0)
    }

    func testTheGoalLineChangesNothingAwayFromIt() {
        for seed in UInt64(1)...40 {
            let free = pocket(set: 7, interiorFirst: seed % 2 == 0, saw: seed % 3 == 0, ownGoal: nil, seed: seed)
            let midfield = pocket(set: 7, interiorFirst: seed % 2 == 0, saw: seed % 3 == 0, ownGoal: 40, seed: seed)
            for step in 0...50 {
                XCTAssertEqual(free.depth(at: Double(step) * 0.1), midfield.depth(at: Double(step) * 0.1))
            }
        }
    }

    func testASetPointAlreadyInTheEndZoneIsLeftAlone() {
        // Inside his own five the three-step set is behind the goal line, and a sack there is still a safety.
        let backed = pocket(set: ThrowGeometry.threeStepSet, interiorFirst: false, saw: false, ownGoal: 3, seed: 9)
        XCTAssertEqual(backed.depth(at: backed.dropTime), ThrowGeometry.threeStepSet, accuracy: 0.001)
    }

    func testTheRushAlertGrowsTowardTheGoalLine() {
        XCTAssertEqual(BackedUpCall.rushAlert(spot: 10), 0)
        XCTAssertEqual(BackedUpCall.rushAlert(spot: 45), 0)
        XCTAssertGreaterThan(BackedUpCall.rushAlert(spot: 6), BackedUpCall.rushAlert(spot: 9))
        XCTAssertGreaterThan(BackedUpCall.rushAlert(spot: 1), BackedUpCall.rushAlert(spot: 6))
        XCTAssertLessThanOrEqual(BackedUpCall.rushAlert(spot: 1), 0.25)
    }
}
