import XCTest
@testable import PersonnelCore

final class SafetyKickAtQuarterTests: XCTestCase {
    func testTheActiveSpecialistsCompeteForTheSafetyKick() throws {
        var club = Career(seed: 81802).clubs[0]
        let kicker = try XCTUnwrap(club.players.firstIndex { $0.position == .k })
        let punter = try XCTUnwrap(club.players.firstIndex { $0.position == .p })
        club.players[kicker].skills.power = 90
        club.players[kicker].skills.technique = 90
        club.players[punter].skills.power = 65
        club.players[punter].skills.technique = 70
        var roster = try AvailableRoster(club)
        let first = SafetyKick.specialist(on: roster)
        XCTAssertEqual(first.id, club.players[kicker].id)
        XCTAssertTrue(roster.withdraw(first))
        XCTAssertEqual(SafetyKick.specialist(on: roster).id, club.players[punter].id)
        club.players[punter].skills.power = 98
        club.players[punter].skills.technique = 98
        XCTAssertEqual(SafetyKick.specialist(on: try AvailableRoster(club)).id, club.players[punter].id)
        var a = RandomSource(seed: 106), b = a
        let powerful = SafetyKick.flight(with: club.players[punter], random: &a)
        let weaker = SafetyKick.flight(with: roster.specialist(.p), random: &b)
        XCTAssertGreaterThan(powerful, weaker)
    }

    func testLiveGamebookPreservesQuarterRestartAndNormalHalftimeKick() throws {
        let clubs = Career(seed: 774992).clubs
        let home = clubs[7], away = clubs[8]
        for period in [2, 3] {
            var receivers = Set<Int>()
            for seed in UInt64(0)..<256 {
                var game = try FootballGame(home: home, away: away, seed: seed,
                    regulationQuarter: period, seconds: 1, homeDriveAt: 1, homeTimeouts: 0,
                    homeDown: 3, yardsToGo: 12, awayTimeouts: 0)
                let score = try XCTUnwrap(game.advance())
                guard score.kind == .sack && score.points == 2 else { continue }
                XCTAssertEqual(score.quarter, period)
                XCTAssertEqual(score.scoringSeconds, 0)
                XCTAssertEqual(score.spot + score.yards, 0)
                XCTAssertEqual(score.scoringTeam, away.id)
                XCTAssertEqual(game.record.homePoints, 0)
                XCTAssertEqual(game.record.awayPoints, 2)
                let restart = try XCTUnwrap(game.advance())
                XCTAssertEqual(restart.kind, .kickoff)
                XCTAssertEqual(restart.quarter, period + 1)
                XCTAssertEqual(restart.seconds, 900)
                if period == 3 {
                    XCTAssertEqual(restart.safetyKick?.kickingClub, score.offenseID)
                    XCTAssertEqual(restart.offenseID, score.scoringTeam)
                } else {
                    var opening = try FootballGame(home: home, away: away, seed: seed)
                    let firstReceiver = try XCTUnwrap(opening.advance()).offenseID
                    XCTAssertEqual(restart.offenseID, firstReceiver == home.id ? away.id : home.id)
                    XCTAssertNil(restart.safetyKick)
                    XCTAssertNil(restart.onside)
                }
                receivers.insert(restart.offenseID)
                if period == 3 || receivers.count == 2 { break }
            }
            XCTAssertEqual(receivers, period == 2 ? [home.id, away.id] : [away.id])
        }
    }
}
