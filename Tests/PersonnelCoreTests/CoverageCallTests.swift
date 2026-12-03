import XCTest
@testable import PersonnelCore

/// #66: the coordinator calls the rush count and the coverage behind it separately.
final class CoverageCallTests: XCTestCase {
    func testEveryStaffCanPairEitherCoverageWithEitherRush() {
        for scheme in Coverage.allCases {
            for five in [false, true] {
                let man = CoverageCall.manShare(scheme: scheme, fiveRushers: five)
                XCTAssertGreaterThan(man, 0)
                XCTAssertLessThan(man, 1)
                XCTAssertEqual(CoverageCall.shell(scheme: scheme, fiveRushers: five, draw: 0), .press)
                let zone = CoverageCall.shell(scheme: scheme, fiveRushers: five, draw: 0.999)
                XCTAssertNotEqual(zone, .press)
            }
            // A staff blitzes from man more often than it plays man with four.
            XCTAssertGreaterThan(CoverageCall.manShare(scheme: scheme, fiveRushers: true),
                                 CoverageCall.manShare(scheme: scheme, fiveRushers: false))
        }
        // A zone pressure rotates into three deep and three under; four rushers keep the staff's own zone.
        XCTAssertEqual(CoverageCall.shell(scheme: .quarters, fiveRushers: true, draw: 0.999), .disguise)
        XCTAssertEqual(CoverageCall.shell(scheme: .quarters, fiveRushers: false, draw: 0.999), .quarters)
        XCTAssertEqual(CoverageCall.shell(scheme: .press, fiveRushers: false, draw: 0.999), .disguise)
    }

    func testGamesPlayAllFourPairingsAndChartTheRushersOnTheField() throws {
        var pairings: [String: Int] = [:]
        var manReads = 0, zoneReads = 0
        for seed in UInt64(66001)...66002 {
            let league = Career(seed: seed)
            for fixture in league.schedule where fixture.week <= 4 {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: seed &* 1000 &+ UInt64(fixture.id))
                let record = game.finish()
                for event in record.events {
                    guard let shell = event.coverage, let pass = event.pass else { continue }
                    let key = (pass.blitz == nil ? "four" : "five") + (shell == .press ? " man" : " zone")
                    pairings[key, default: 0] += 1
                    if event.coverID != nil { shell == .press ? (manReads += 1) : (zoneReads += 1) }
                    if let blitz = pass.blitz {
                        // The fifth rusher is a named defender on the field, not one of the four charted linemen.
                        XCTAssertTrue(event.defensiveUnit.contains(blitz.rusherID))
                        XCTAssertNotEqual(blitz.rusherID, pass.otherRush?.rusherID)
                    }
                }
                let work = record.players.values.compactMap { $0.film?.assignments }
                XCTAssertEqual(work.reduce(0) { $0 + $1.manReads } + work.reduce(0) { $0 + $1.zoneReads },
                               record.events.filter { $0.coverage != nil && $0.pass != nil && $0.coverID != nil }.count)
            }
        }
        for key in ["four man", "four zone", "five man", "five zone"] {
            XCTAssertGreaterThan(pairings[key, default: 0], 40, key)
        }
        XCTAssertGreaterThan(manReads, 0)
        XCTAssertGreaterThan(zoneReads, 0)
    }
}
