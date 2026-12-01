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
        // A different kickoff spot changes which offense is backed up at the end of a quarter.
        let fixtures: [(UInt64, Int, Int)] = [(31628, 47, 3), (31628, 178, 2),
                                              (73154, 103, 3), (33809, 49, 2)]
        var witnessed = Set<Int>()
        for (universe, id, period) in fixtures where !witnessed.contains(period) {
            let league = Career(seed: universe)
            let fixture = try XCTUnwrap(league.schedule.first { $0.id == id })
            let seed = universe &* 0x9e3779b97f4a7c15 &+ UInt64(id)
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away], seed: seed)
            let book = game.finish()
            guard let index = book.events.firstIndex(where: { $0.quarter == period && $0.points == 2 && $0.scoringSeconds == 0 }) else { continue }
            witnessed.insert(period)
            let score = book.events[index], restart = book.events[index + 1]
            XCTAssertEqual(score.kind, .sack)
            XCTAssertEqual(restart.kind, .kickoff)
            XCTAssertEqual(restart.quarter, period + 1)
            XCTAssertEqual(restart.seconds, 900)
            if period == 3 {
                XCTAssertEqual(restart.safetyKick?.kickingClub, score.offenseID)
                XCTAssertEqual(restart.offenseID, score.scoringTeam)
            } else {
                XCTAssertNil(restart.safetyKick)
                XCTAssertNil(restart.onside)
            }
        }
        XCTAssertEqual(witnessed, [2, 3])
    }
}
