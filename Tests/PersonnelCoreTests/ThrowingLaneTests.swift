import XCTest
@testable import PersonnelCore

final class ThrowingLaneTests: XCTestCase {
    private func front(_ clubs: [GameClub], blockerTechnique: Double? = nil) throws -> ThrowingLaneFront {
        let defense = clubs[3], offense = clubs[0]
        let edge = try XCTUnwrap(defense.depth(at: .edge).first)
        let tackle = try XCTUnwrap(defense.depth(at: .dt).first)
        var guardPlayer = try XCTUnwrap(offense.depth(at: .og).first)
        var tackleBlocker = try XCTUnwrap(offense.depth(at: .ot).first)
        if let blockerTechnique {
            guardPlayer.skills.technique = blockerTechnique
            tackleBlocker.skills.technique = blockerTechnique
        }
        return ThrowingLaneFront(edge: (edge, tackleBlocker), inside: (tackle, guardPlayer), rushSide: 1, insideOverCenter: false)
    }

    func testOnlyAThrowLowEnoughAndInsideHisReachCanBeTouched() throws {
        let clubs = Career(seed: 51272).clubs
        let lane = try front(clubs)
        let qb = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        var short = 0, lofted = 0, wide = 0
        for seed in 1...4_000 {
            // A quick throw over the guard's side, a deep throw down the same line, and a throw to the far side.
            let quick = ThrowGeometry(depthBehindLine: 6, lateralDistance: 2, airYards: 7)
            let deep = ThrowGeometry(depthBehindLine: 7, lateralDistance: 6, airYards: 32)
            if ThrowingLane.deflection(front: lane, edgeArrival: 4, insideArrival: 4, quarterback: qb, geometry: quick,
                                       catchSign: 1, flight: 0.45, release: 1.9, seed: UInt64(seed)) != nil { short += 1 }
            if ThrowingLane.deflection(front: lane, edgeArrival: 4, insideArrival: 4, quarterback: qb, geometry: deep,
                                       catchSign: 1, flight: 1.6, release: 2.6, seed: UInt64(seed)) != nil { lofted += 1 }
            if ThrowingLane.deflection(front: lane, edgeArrival: 4, insideArrival: 4, quarterback: qb, geometry: quick,
                                       catchSign: -1, flight: 0.45, release: 1.9, seed: UInt64(seed)) != nil { wide += 1 }
        }
        XCTAssertGreaterThan(short, 40)
        XCTAssertEqual(lofted, 0)
        XCTAssertLessThan(wide, short / 3)
        XCTAssertGreaterThan(ThrowingLane.height(at: 0.2, flight: 1.6), ThrowingLane.height(at: 0.2, flight: 0.45))
    }

    func testABlockerWhoKeepsHisHandsDownPreventsMoreDeflections() throws {
        let clubs = Career(seed: 51272).clubs
        let qb = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let quick = ThrowGeometry(depthBehindLine: 6, lateralDistance: 2, airYards: 7)
        func count(_ technique: Double) throws -> Int {
            let lane = try front(clubs, blockerTechnique: technique)
            return (1...6_000).filter { seed in
                ThrowingLane.deflection(front: lane, edgeArrival: 4, insideArrival: 4, quarterback: qb, geometry: quick,
                                        catchSign: 1, flight: 0.45, release: 1.9, seed: UInt64(seed)) != nil
            }.count
        }
        XCTAssertLessThan(try count(90), try count(50))
    }

    func testABattedPassFallsDeadOrIsSecuredByTheDefenderWhoCaughtIt() throws {
        let clubs = Career(seed: 51272).clubs
        let offense = clubs[0], defense = clubs[3]
        let qb = try XCTUnwrap(offense.depth(at: .qb).first)
        let receiver = try XCTUnwrap(offense.depth(at: .wr).first)
        let back = try XCTUnwrap(offense.depth(at: .rb).first)
        let corner = try XCTUnwrap(defense.depth(at: .cb).first)
        let linebacker = try XCTUnwrap(defense.depth(at: .lb).first)
        var matchup = PassMatchup(quarterback: qb, receiver: receiver, outlet: back, protection: 70,
                                  rush: 67, coverage: 74, attack: .quick, shell: .quarters, yardsToGoal: 60)
        matchup.duties = CoverageDuties(short: corner, deep: corner, outlet: linebacker)
        let lane = try front(clubs)
        matchup.interiorRush = (70, 67)
        matchup.rushPersonnel = (lane.edge.rusher, lane.inside.rusher)
        let older = matchup
        matchup.throwingLane = lane
        let front = Set([lane.edge.rusher.id, lane.inside.rusher.id])
        var batted = 0, secured = Set<String>()
        for seed in 1...30_000 {
            let play = Passing.resolve(matchup, seed: UInt64(seed))
            // Older fixtures have no front in the throwing lane and never chart a deflection.
            if seed <= 2_000 { XCTAssertNil(Passing.resolve(older, seed: UInt64(seed)).lineDeflection) }
            guard let tip = play.lineDeflection else { continue }
            batted += 1
            XCTAssertTrue(front.contains(tip.batterID))
            XCTAssertNil(play.catchPointDefenderID)
            XCTAssertEqual(play.catchable, false)
            XCTAssertLessThan(tip.spot, 1)
            switch play.result {
            case .incomplete:
                XCTAssertNil(tip.catcherID)
                XCTAssertEqual(play.breakupByID, tip.batterID)
                XCTAssertEqual(play.breakupContact, .line)
            case .intercepted:
                let catcher = try XCTUnwrap(tip.catcherID)
                XCTAssertTrue(front.contains(catcher) || catcher == linebacker.id)
                XCTAssertNil(play.breakupByID)
                secured.insert(catcher == tip.batterID ? "batter" : "teammate")
                let reopened = try PropertyListDecoder().decode(PassEvidence.self, from: PropertyListEncoder().encode(play))
                XCTAssertEqual(reopened.lineDeflection, tip)
            default: XCTFail("A batted pass is incomplete or intercepted")
            }
        }
        XCTAssertGreaterThan(batted, 30)
        XCTAssertTrue(secured.contains("batter"))
    }
}
