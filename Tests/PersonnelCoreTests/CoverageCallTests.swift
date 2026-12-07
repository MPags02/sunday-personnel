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

    /// #388: the down and distance tilt each staff's own calls without replacing them.
    func testMoneyDownsTiltEachStaffsOwnCalls() {
        let first = CoverageCall.situationLean(down: 1, distance: 10)
        XCTAssertEqual(first.man, 1); XCTAssertEqual(first.blitz, 1)
        for distance in 1...9 {
            let third = CoverageCall.situationLean(down: 3, distance: distance)
            XCTAssertGreaterThan(third.man, 1.5, "man on 3rd and \(distance)")
            XCTAssertEqual(CoverageCall.situationLean(down: 4, distance: distance).man, third.man)
        }
        // Short of the sticks the throw comes out quickly, so fewer come than when the route must develop.
        XCTAssertLessThan(CoverageCall.situationLean(down: 3, distance: 4).blitz, CoverageCall.situationLean(down: 3, distance: 7).blitz)
        XCTAssertLessThan(CoverageCall.situationLean(down: 2, distance: 12).blitz, 1)
        XCTAssertLessThan(CoverageCall.situationLean(down: 3, distance: 12).man, 1)
        for scheme in Coverage.allCases {
            let lean = CoverageCall.situationLean(down: 3, distance: 4).man
            let plain = CoverageCall.manShare(scheme: scheme, fiveRushers: false)
            let leaned = CoverageCall.manShare(scheme: scheme, fiveRushers: false, lean: lean)
            XCTAssertGreaterThan(leaned, plain); XCTAssertLessThan(leaned, 1)
        }
        // A man staff still plays more man on a money down than a split-safety staff does.
        let lean = CoverageCall.situationLean(down: 3, distance: 4).man
        XCTAssertGreaterThan(CoverageCall.manShare(scheme: .press, fiveRushers: false, lean: lean),
                             CoverageCall.manShare(scheme: .quarters, fiveRushers: false, lean: lean))
        XCTAssertEqual(CoverageCall.leaned(0.3, by: 1), 0.3)
    }

    func testGamesPlayMoreManOnThirdAndMediumThanOnFirstAndTen() throws {
        let clubs = Career(seed: 388_001).clubs
        var first = (man: 0, n: 0), third = (man: 0, n: 0)
        // Cycle through every defense with several opponents. Start with the original 30 fixtures,
        // which produce only about 160 third-and-medium calls between them.
        let gamesPerClub = 6
        for gameNumber in 1...(clubs.count * gamesPerClub) {
            let home = gameNumber % clubs.count
            let round = (gameNumber - 1) / clubs.count
            let away = (home + 7 + 2 * round) % clubs.count
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: UInt64(gameNumber))
            for play in game.finish().events {
                guard let shell = play.coverage else { continue }
                let man = shell == .press ? 1 : 0
                if play.down == 1 && play.toGo == 10 { first.man += man; first.n += 1 }
                if play.down == 3 && (3...5).contains(play.toGo) { third.man += man; third.n += 1 }
            }
        }
        XCTAssertGreaterThanOrEqual(first.n, 1_000)
        XCTAssertGreaterThanOrEqual(third.n, 700)
        let firstShare = Double(first.man) / Double(max(1, first.n))
        let thirdShare = Double(third.man) / Double(max(1, third.n))
        XCTAssertGreaterThan(thirdShare, firstShare + 0.05,
                             "First-and-ten man calls: \(first.man)/\(first.n), third-and-medium: \(third.man)/\(third.n)")
    }
}
