import XCTest
@testable import PersonnelCore

final class RedZoneRouteTests: XCTestCase {
    func testOneStepOutsideFadeReadsTheActualReleaseBeforeTheFullRouteDevelops() throws {
        let clubs = Career(seed: 64_511).clubs
        let receiver = clubs[0].depth(at: .wr)[0], passer = clubs[0].depth(at: .qb)[0]
        let corner = clubs[1].depth(at: .cb)[0], outlet = clubs[0].depth(at: .rb)[0]
        var look = PassMatchup(quarterback: passer, receiver: receiver, outlet: outlet, protection: 83, rush: 60,
                              coverage: 70, attack: .spread, shell: .press, yardsToGoal: 2)
        look.duties = CoverageDuties(short: corner, deep: corner, outlet: clubs[1].depth(at: .lb)[0])
        let call = try XCTUnwrap(VerticalPlayCall(down: 1, distance: 2, goal: 2, expedited: false, screen: false,
                                                 primary: .outside, secondary: .slot, shell: .press))
        look.verticalCall = call
        var wonAgainstPress = 0, wonAgainstBackup = 0, samples = 0
        for seed in UInt64(1)...512 where call.offersPrimaryShot(look, seed: seed) {
            let route = try XCTUnwrap(call.landmark(for: receiver, at: .outside, goal: 2, seed: seed))
            guard route.pattern == .fade else {
                XCTAssertNil(OneStepFade(landmark: route, split: .outside, matchup: look))
                continue
            }
            var strong = look, weak = look
            strong.duties?.deep.skills.technique = 92
            strong.duties?.deep.skills.power = 89
            weak.duties?.deep.skills.technique = 46
            weak.duties?.deep.skills.power = 48
            let first = Passing.resolve(strong, seed: seed), second = Passing.resolve(weak, seed: seed)
            XCTAssertEqual(first.routeTime, second.routeTime, accuracy: 0.0001)
            XCTAssertLessThan(first.routeTime, route.window - 0.35)
            XCTAssertNil(OneStepFade(landmark: route, split: .slot, matchup: look))
            weak.quarterback.skills.awareness = 42
            strong.quarterback.skills.awareness = 90
            XCTAssertLessThan(Passing.resolve(strong, seed: seed).routeTime, Passing.resolve(weak, seed: seed).routeTime)
            weak.yardsToGoal = 11
            XCTAssertNil(OneStepFade(landmark: route, split: .outside, matchup: weak))
            wonAgainstPress += first.separated ? 1 : 0
            wonAgainstBackup += second.separated ? 1 : 0
            samples += 1
        }
        XCTAssertGreaterThan(samples, 35)
        XCTAssertGreaterThan(wonAgainstBackup, wonAgainstPress)
    }

    func testOutsideFadeAndAttachedCornerHaveTheirOwnLandmarksAndClocks() throws {
        let club = Career(seed: 64_511).clubs[0]
        let wideout = club.depth(at: .wr)[0], tightEnd = club.depth(at: .te)[0]
        let press = RedZoneRoutes(goal: 8, shell: .press, safetyDown: false)
        let quarters = RedZoneRoutes(goal: 8, shell: .quarters, safetyDown: false)
        let safetyInBox = RedZoneRoutes(goal: 8, shell: .quarters, safetyDown: true)
        var outsideFades = 0, attachedFades = 0, outsideCorners = 0, attachedCorners = 0
        var safetyHighPosts = 0, safetyDownPosts = 0, depths = Set<Int>()
        var windows = [VerticalPattern: [Double]]()
        for seed in UInt64(1)...1024 {
            let outside = press.landmark(for: wideout, at: .outside, seed: seed)
            let attached = press.landmark(for: tightEnd, at: .attached, seed: seed)
            outsideFades += outside.pattern == .fade ? 1 : 0
            attachedFades += attached.pattern == .fade ? 1 : 0
            outsideCorners += outside.pattern == .corner ? 1 : 0
            attachedCorners += attached.pattern == .corner ? 1 : 0
            safetyDownPosts += safetyInBox.landmark(for: tightEnd, at: .slot, seed: seed).pattern == .post ? 1 : 0
            safetyHighPosts += quarters.landmark(for: tightEnd, at: .slot, seed: seed).pattern == .post ? 1 : 0
            windows[outside.pattern, default: []].append(outside.window)
            let fromEighteen = RedZoneRoutes(goal: 18, shell: .disguise, safetyDown: false)
            depths.insert(fromEighteen.landmark(for: wideout, at: .outside, seed: seed).depth)
            XCTAssertLessThan(outside.depth, 18)
        }
        XCTAssertGreaterThan(outsideFades, attachedFades)
        XCTAssertGreaterThan(attachedCorners, outsideCorners)
        XCTAssertGreaterThan(safetyDownPosts, safetyHighPosts)
        XCTAssertLessThan(try XCTUnwrap(depths.min()), 18)
        XCTAssertGreaterThan(try XCTUnwrap(depths.max()), 18)
        let fades = try XCTUnwrap(windows[.fade]), posts = try XCTUnwrap(windows[.post]), corners = try XCTUnwrap(windows[.corner])
        let averageFade = fades.reduce(0, +) / Double(fades.count)
        XCTAssertGreaterThan(posts.reduce(0, +) / Double(posts.count), averageFade + 0.25)
        XCTAssertGreaterThan(corners.reduce(0, +) / Double(corners.count), averageFade + 0.25)
    }

    func testTheIntendedLaneAndPlacementCanCarryABallBeyondTheBoundary() throws {
        let club = Career(seed: 64_511).clubs[0]
        let qb = club.depth(at: .qb)[0], wr = club.depth(at: .wr)[0]
        let fade = VerticalLandmark(pattern: .fade, depth: 15, window: 2.1, widthFromCenter: 25.6)
        let post = VerticalLandmark(pattern: .post, depth: 15, window: 2.6, widthFromCenter: 6)
        let uncharted = VerticalLandmark(pattern: .go, depth: 15, window: 2.1)
        var outside = 0, endLine = 0
        for seed in UInt64(1)...128 {
            let wide = ThrowGeometry.pocket(airYards: 15, alignment: .outside, releaseTime: 2.1, seed: seed, widthFromCenter: 25.6)
            let inside = ThrowGeometry.pocket(airYards: 15, alignment: .outside, releaseTime: 2.1, seed: seed, widthFromCenter: 6)
            XCTAssertEqual(wide.depthBehindLine, inside.depthBehindLine)
            XCTAssertGreaterThan(wide.length, inside.length)
            XCTAssertNil(fade.missedBoundary(geometry: wide, goal: 8, passer: qb, receiver: wr, open: true,
                                              pressured: false, placement: 0, seed: seed))
            XCTAssertNil(uncharted.missedBoundary(geometry: wide, goal: 8, passer: qb, receiver: wr, open: false,
                                                   pressured: true, placement: 0.999, seed: seed))
            let miss = fade.missedBoundary(geometry: wide, goal: 8, passer: qb, receiver: wr, open: false,
                                           pressured: true, placement: 0.98, seed: seed)
            if miss == .sideline { outside += 1 }
            if miss == .endLine { endLine += 1 }
            XCTAssertNotEqual(post.missedBoundary(geometry: inside, goal: 8, passer: qb, receiver: wr, open: false,
                                                   pressured: true, placement: 0.98, seed: seed), .sideline)
        }
        XCTAssertGreaterThan(outside, 0)
        XCTAssertGreaterThan(endLine, 0)
    }

    func testTheCalledRouteCanLoseToCoverageOrPressureBeforeTheQuarterbackThrows() throws {
        let clubs = Career(seed: 64_513).clubs
        var callingFirst = Set<VerticalPattern>(), otherOptions = Set<PassResult>()
        var endZoneCatch = false, secondTarget = false, boundaryMiss = false
        for seed in 1...96 {
            var game = try FootballGame(home: clubs[seed % 32], away: clubs[(seed + 7) % 32], seed: UInt64(66_000 + seed))
            var looks = [Int: (PassMatchup, UInt64)]()
            game.observePass = { _, index, matchup, draw in looks[index] = (matchup, draw) }
            for play in game.finish().events {
                guard let (look, draw) = looks[play.id], (6...20).contains(look.yardsToGoal),
                      let call = look.verticalCall, let p = play.pass else { continue }
                if let miss = p.boundaryMiss {
                    XCTAssertEqual(p.result, .incomplete)
                    XCTAssertNotNil(play.targetID)
                    XCTAssertEqual(play.yards, 0)
                    XCTAssertNil(p.breakupByID)
                    XCTAssertNil(p.catchPointDefenderID)
                    XCTAssertEqual(p.catchable, false)
                    XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "Throw" && $0.value == miss.rawValue })
                    boundaryMiss = true
                }
                if let family = p.firstVerticalPattern {
                    let first = try XCTUnwrap(call.landmark(for: look.receiver, at: call.primary, goal: look.yardsToGoal, seed: draw))
                    XCTAssertEqual(family, first.pattern)
                    let lead = OneStepFade(landmark: first, split: call.primary, matchup: look)?.leadTime ?? 0
                    XCTAssertEqual(p.routeTime, first.window - lead, accuracy: 0.0001)
                    callingFirst.insert(family)
                    if play.targetID == look.receiver.id, let air = p.targetAirYards {
                        XCTAssertEqual(air, first.depth)
                        if air > look.yardsToGoal && p.result == .caught {
                            XCTAssertEqual(play.yards, look.yardsToGoal)
                            XCTAssertGreaterThanOrEqual(play.points, 6)
                            endZoneCatch = true
                        }
                    } else if p.target == .outlet || p.target == nil { otherOptions.insert(p.result) }
                }
                if let second = p.secondRead, second.targeted, let pattern = second.verticalPattern, let receiver = look.secondRoute?.receiver {
                    let plan = try XCTUnwrap(call.landmark(for: receiver, at: call.secondary, goal: look.yardsToGoal,
                                                           seed: draw ^ 0xc5723ba4853f6e24))
                    XCTAssertEqual(pattern, plan.pattern)
                    XCTAssertEqual(play.targetID, receiver.id)
                    XCTAssertEqual(p.targetAirYards, plan.depth)
                    XCTAssertGreaterThanOrEqual(p.actionTime, second.readyTime)
                    secondTarget = true
                }
            }
            if callingFirst.count == 4, endZoneCatch, secondTarget, boundaryMiss, otherOptions.contains(.sacked), otherOptions.contains(.caught) { break }
        }
        XCTAssertEqual(callingFirst, [.fade, .go, .post, .corner])
        XCTAssertTrue(endZoneCatch && secondTarget && boundaryMiss)
        XCTAssertTrue(otherOptions.contains(.sacked) && otherOptions.contains(.caught))
    }
}
