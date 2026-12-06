import XCTest
@testable import PersonnelCore

final class InterceptionOpportunityTests: XCTestCase {
    func testUnchartedShortMarkerMustSeeTheThrowToInterceptIt() throws {
        let clubs = Career(seed: 51272).clubs
        let offense = clubs[0], defense = clubs[3]
        let qb = try XCTUnwrap(offense.depth(at: .qb).first)
        let receiver = try XCTUnwrap(offense.depth(at: .wr).first)
        let back = try XCTUnwrap(offense.depth(at: .rb).first)
        let corner = try XCTUnwrap(defense.depth(at: .cb).first)
        let outlet = try XCTUnwrap(defense.depth(at: .lb).first)
        var matchup = PassMatchup(quarterback: qb, receiver: receiver, outlet: back, protection: 70,
                                  rush: 67, coverage: 74, attack: .spread, shell: .press)
        matchup.duties = CoverageDuties(short: corner, deep: corner, outlet: outlet)
        var shortPicks = 0
        for seed: UInt64 in 1...20_000 {
            let pass = Passing.resolve(matchup, seed: seed)
            guard pass.result == .intercepted, pass.catchPointDefenderID == nil,
                  let air = pass.targetAirYards, air < FieldCatchPoint.markerChartDepth else { continue }
            shortPicks += 1
            XCTAssertEqual(pass.interceptionStart?.drove, true)
        }
        XCTAssertGreaterThan(shortPicks, 0)
    }

    func testHandsDecideAReachedChanceWithoutOpeningTheRouteOrMovingItsThrow() throws {
        let clubs = Career(seed: 51272).clubs
        let offense = clubs[0], defense = clubs[3]
        let qb = try XCTUnwrap(offense.depth(at: .qb).first)
        let receiver = try XCTUnwrap(offense.depth(at: .wr).first)
        let back = try XCTUnwrap(offense.depth(at: .rb).first)
        let corner = try XCTUnwrap(defense.depth(at: .cb).first)
        let outlet = try XCTUnwrap(defense.depth(at: .lb).first)
        var weak = PassMatchup(quarterback: qb, receiver: receiver, outlet: back, protection: 70,
                               rush: 67, coverage: 74, attack: .spread, shell: .press)
        weak.duties = CoverageDuties(short: corner, deep: corner, outlet: outlet)
        weak.duties?.short.skills.hands = 45
        weak.duties?.deep.skills.hands = 45
        var strong = weak
        strong.duties?.short.skills.hands = 90
        strong.duties?.deep.skills.hands = 90
        var seen = Set<String>()
        for seed in 1...20_000 {
            let low = Passing.resolve(weak, seed: UInt64(seed))
            let high = Passing.resolve(strong, seed: UInt64(seed))
            XCTAssertEqual(low.interceptionAttemptID, high.interceptionAttemptID)
            if high.interceptionAttemptID == nil {
                XCTAssertEqual(low.result, high.result)
                if high.result == .intercepted { seen.insert("ordinary interception") }
                if high.result == .caught { seen.insert("ordinary catch") }
            } else {
                XCTAssertEqual(high.interceptionAttemptID, high.catchPointDefenderID)
                XCTAssertEqual(high.interceptionAttemptID, corner.id)
                XCTAssertEqual(low.actionTime, high.actionTime)
                XCTAssertEqual(low.pressureTime, high.pressureTime)
                XCTAssertEqual(low.targetAirYards, high.targetAirYards)
                XCTAssertEqual(low.targetOpen, high.targetOpen)
                if low.result != high.result {
                    XCTAssertEqual(low.result, .incomplete)
                    XCTAssertEqual(low.breakupByID, corner.id)
                    XCTAssertEqual(low.breakupContact, .ball)
                    XCTAssertEqual(high.result, .intercepted)
                    XCTAssertNil(high.breakupByID)
                    let reopened = try PropertyListDecoder().decode(PassEvidence.self, from: PropertyListEncoder().encode(high))
                    XCTAssertEqual(reopened.interceptionAttemptID, corner.id)
                    seen.insert("secured")
                } else if low.result == .intercepted { seen.insert("both secure") }
                else { seen.insert("both break up") }
            }
            if seen.count == 5 { break }
        }
        XCTAssertEqual(seen, ["ordinary interception", "ordinary catch", "secured", "both secure", "both break up"])
    }
}
