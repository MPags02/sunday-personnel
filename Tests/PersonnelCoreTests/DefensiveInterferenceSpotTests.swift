import XCTest
@testable import PersonnelCore

final class DefensiveInterferenceSpotTests: XCTestCase {
    func testLiveInterferenceFollowsTheResolvedThrowAndAwardsAFirstDown() throws {
        var deepFlags = 0
        var endZoneFlags = 0
        var placedFirstDowns = 0
        var shortIncompletions = 0
        var battedIncompletions = 0
        for seed: UInt64 in [39067, 64513] {
            let career = Career(seed: seed)
            for fixture in career.schedule.prefix(96) {
                var game = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                            seed: seed * 1_000 + UInt64(fixture.id), roof: StadiumRoof.of(club: fixture.home))
                var observed: [Int: (matchup: PassMatchup, draw: UInt64)] = [:]
                game.observePass = { _, id, matchup, draw in observed[id] = (matchup, draw) }
                let events = game.finish().events
                for (index, event) in events.enumerated() {
                    if event.kind == .incompletion, let pass = event.pass {
                        if let tip = pass.lineDeflection {
                            battedIncompletions += 1
                            XCTAssertEqual(pass.breakupByID, tip.batterID)
                            XCTAssertEqual(pass.breakupContact, .line)
                        } else if let depth = pass.targetAirYards, depth <= 1 {
                            shortIncompletions += 1
                        }
                    }
                    guard event.kind == .defensivePenalty, event.detail.hasPrefix("Pass interference on ") else { continue }
                    let context = "career \(seed), fixture \(fixture.id), play \(event.id)"
                    let input = try XCTUnwrap(observed[event.id], context)
                    let throwBeforeFlag = Passing.resolve(input.matchup, seed: input.draw)
                    let depth = try XCTUnwrap(throwBeforeFlag.targetAirYards, context)
                    XCTAssertNil(throwBeforeFlag.lineDeflection, "A tipped pass drew interference in \(context)")
                    XCTAssertGreaterThan(depth, 1, "Interference was called within one yard in \(context)")
                    XCTAssertEqual(event.yards, min(99 - event.spot, depth), "Wrong interference placement in \(context)")
                    XCTAssertTrue(event.firstDown, context)
                    XCTAssertNil(event.pass, context)
                    XCTAssertNil(event.passerID, context)
                    XCTAssertNil(BoxStat.passing.contribution(event, for: event.offenseID), context)
                    if depth >= 25 && event.spot + depth < 100 { deepFlags += 1 }
                    if event.spot + depth >= 100 {
                        endZoneFlags += 1
                        XCTAssertEqual(event.spot + event.yards, 99, context)
                    }
                    guard index + 1 < events.count else { continue }
                    let next = events[index + 1]
                    guard next.quarter == event.quarter && next.kind != .kickoff else { continue }
                    XCTAssertEqual(next.offenseID, event.offenseID, context)
                    XCTAssertEqual(next.spot, event.spot + event.yards, context)
                    XCTAssertEqual(next.down, 1, context)
                    placedFirstDowns += 1
                }
            }
        }
        XCTAssertGreaterThan(deepFlags, 0)
        XCTAssertGreaterThan(endZoneFlags, 0)
        XCTAssertGreaterThan(placedFirstDowns, 0)
        XCTAssertGreaterThan(shortIncompletions, 0)
        XCTAssertGreaterThan(battedIncompletions, 0)
    }
}
