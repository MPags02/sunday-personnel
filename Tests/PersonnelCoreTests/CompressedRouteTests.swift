import XCTest
@testable import PersonnelCore

/// Inside the opponent's 22 the coordinator still calls fades, posts and corners, shaped by the short field (#37).
final class CompressedRouteTests: XCTestCase {
    private func matchup(attack: Attack = .spread, shell: Coverage = .disguise) -> PassMatchup {
        let club = Career(seed: 64511).clubs[0]
        return PassMatchup(quarterback: club.depth(at: .qb)[0], receiver: club.depth(at: .wr)[0], outlet: club.depth(at: .rb)[0],
                           protection: 70, rush: 70, coverage: 70, attack: attack, shell: shell, yardsToGoal: 8, holdsOutlet: false)
    }

    func testEveryGoalToGoDistanceCanCallANamedShot() throws {
        let receiver = matchup().receiver
        for goal in [1, 3, 8, 15, 21] {
            let call = try XCTUnwrap(VerticalPlayCall(down: 1, distance: min(10, goal), goal: goal, expedited: false, screen: false,
                                                      primary: .outside, secondary: .attached, shell: .press))
            let routes = try XCTUnwrap(call.compressed)
            XCTAssertGreaterThan((1...512).filter { call.offersPrimaryShot(matchup(), seed: UInt64($0)) }.count, 0, "goal \(goal)")
            var patterns = Set<VerticalPattern>()
            for seed in UInt64(1)...512 {
                for split in [ReceiverAlignment.outside, .slot, .attached] {
                    let landmark = routes.landmark(for: receiver, at: split, seed: seed)
                    patterns.insert(landmark.pattern)
                    // The ball stays inside the end line, so the planned depth is the charted air yards.
                    XCTAssertLessThan(landmark.depth, goal + 10)
                    XCTAssertEqual(ReceivingPlay.inboundsTarget(landmark.depth, goal: goal, seed: seed), landmark.depth)
                    XCTAssertGreaterThanOrEqual(landmark.window, 1.15)
                }
            }
            XCTAssertEqual(patterns, [.go, .post, .corner], "goal \(goal)")
        }
    }

    func testAlignmentAndCoverageShapeTheRouteFamily() {
        let receiver = matchup().receiver
        func share(_ pattern: VerticalPattern, split: ReceiverAlignment, shell: Coverage = .disguise, safetyDown: Bool = false, goal: Int = 8) -> Int {
            let routes = CompressedRoutes(goal: goal, shell: shell, safetyDown: safetyDown)
            return (UInt64(1)...4096).filter { routes.landmark(for: receiver, at: split, seed: $0).pattern == pattern }.count
        }
        // Outside receivers fade to the boundary; attached ends break to the corner.
        XCTAssertGreaterThan(share(.go, split: .outside), share(.go, split: .attached))
        XCTAssertGreaterThan(share(.corner, split: .attached), share(.corner, split: .outside))
        // Press man invites the fade; a safety in the box opens the post; a short field squeezes the post.
        XCTAssertGreaterThan(share(.go, split: .outside, shell: .press), share(.go, split: .outside, shell: .quarters))
        XCTAssertGreaterThan(share(.post, split: .slot, safetyDown: true), share(.post, split: .slot))
        XCTAssertGreaterThan(share(.post, split: .slot, goal: 10), share(.post, split: .slot, goal: 2))
    }

    func testFadeLeavesSoonerThanBreakingRoutesAtTheSameDepth() {
        let receiver = matchup().receiver
        let routes = CompressedRoutes(goal: 8, shell: .disguise, safetyDown: false)
        var windows = [VerticalPattern: [Double]]()
        for seed in UInt64(1)...4096 {
            let landmark = routes.landmark(for: receiver, at: .slot, seed: seed)
            windows[landmark.pattern, default: []].append(landmark.window)
        }
        func median(_ pattern: VerticalPattern) -> Double { let v = windows[pattern, default: [0]].sorted(); return v[v.count / 2] }
        XCTAssertLessThan(median(.go), median(.post))
        XCTAssertLessThan(median(.go), median(.corner))
    }

    func testAMoneyDownOutsideGoalToGoCallsFewerShots() throws {
        func shots(down: Int, distance: Int) throws -> Int {
            let call = try XCTUnwrap(VerticalPlayCall(down: down, distance: distance, goal: 15, expedited: false, screen: false,
                                                      primary: .outside, secondary: .slot))
            return (1...4096).filter { call.offersPrimaryShot(matchup(), seed: UInt64($0)) }.count
        }
        XCTAssertGreaterThan(try shots(down: 1, distance: 10), try shots(down: 3, distance: 2))
    }
}
