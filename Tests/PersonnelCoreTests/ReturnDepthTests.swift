import Foundation
import XCTest
@testable import PersonnelCore

final class ReturnDepthTests: XCTestCase {
    private func frontOffice() throws -> (Career, Int) {
        var career = Career(seed: 111_428)
        try career.acceptJob(try XCTUnwrap(career.openings.last))
        return (career, try XCTUnwrap(career.userClub))
    }

    func testSplitAssignmentsPersistWithoutChangingWRorCBDepthAndCanRevertIndependently() throws {
        var (career, club) = try frontOffice()
        let before = career.clubs[club], wr = before.depth(at: .wr)[0], cb = before.depth(at: .cb)[0]
        let coach = try AvailableRoster(before)
        XCTAssertNil(before.kickReturnerID)
        XCTAssertNil(before.puntReturnerID)
        let legacy = try JSONEncoder().encode(before)
        let reopened = try JSONDecoder().decode(GameClub.self, from: legacy)
        XCTAssertEqual(try AvailableRoster(reopened).returner(for: .kickoff).id, coach.returner(for: .kickoff).id)
        XCTAssertEqual(career.returnDepthSelection(.punt, for: club), "Coach selects")
        try career.setReturner(wr.id, for: .kickoff, club: club)
        try career.setReturner(cb.id, for: .punt, club: club)
        let saved = try JSONDecoder().decode(GameClub.self, from: JSONEncoder().encode(career.clubs[club]))
        let selected = try AvailableRoster(saved)
        XCTAssertEqual(selected.returner(for: .kickoff).id, wr.id)
        XCTAssertEqual(selected.returner(for: .punt).id, cb.id)
        XCTAssertEqual(saved.depth(at: .wr).map(\.id), before.depth(at: .wr).map(\.id))
        XCTAssertEqual(saved.depth(at: .cb).map(\.id), before.depth(at: .cb).map(\.id))
        XCTAssertEqual(career.returnDepthCandidates(.kickoff, for: club).first?.depth, "WR1 · KR1")
        XCTAssertEqual(career.returnDepthCandidates(.punt, for: club).first?.depth, "CB1 · PR1")
        try career.setReturner(nil, for: .kickoff, club: club)
        let split = try AvailableRoster(career.clubs[club])
        XCTAssertEqual(split.returner(for: .kickoff).id, coach.returner(for: .kickoff).id)
        XCTAssertEqual(split.returner(for: .punt).id, cb.id)
    }

    func testMedicalAndFatigueCoverKeepsTheNamedJobUntilTheGMChangesIt() throws {
        var (career, club) = try frontOffice()
        let player = career.clubs[club].depth(at: .wr)[0]
        try career.setReturner(player.id, for: .punt, club: club)
        var roster = try AvailableRoster(career.clubs[club])
        XCTAssertNotEqual(roster.returner(for: .punt, wear: [player.id: 100]).id, player.id)
        XCTAssertEqual(roster.returner(for: .punt, wear: [:]).id, player.id)
        XCTAssertTrue(roster.withdraw(player))
        XCTAssertNotEqual(roster.returner(for: .punt).id, player.id)
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex(where: { $0.id == player.id }))
        career.clubs[club].players[index].weeksOut = 3
        XCTAssertThrowsError(try career.setReturner(player.id, for: .kickoff, club: club))
        try career.placeOnIR(player.id)
        XCTAssertTrue(career.returnDepthSelection(.punt, for: club).contains("Injured reserve"))
        XCTAssertNil(career.returnDepthCandidates(.punt, for: club).first { $0.id == player.id })
        career.market?.reserves?.injured[club]?[0].weeksOut = 0
        career.completeIRWaitingPeriod(for: club)
        try career.activateReserve(player.id)
        XCTAssertEqual(try AvailableRoster(career.clubs[club]).returner(for: .punt).id, player.id)
        try career.release(player.id)
        XCTAssertNil(career.clubs[club].puntReturnerID)
    }

    func testOnlyTheOwningGMCanAssignAnEligibleActivePlayer() throws {
        var (career, club) = try frontOffice()
        let other = (club + 1) % career.clubs.count
        let otherWR = career.clubs[other].depth(at: .wr)[0]
        XCTAssertThrowsError(try career.setReturner(otherWR.id, for: .punt, club: other))
        XCTAssertThrowsError(try career.setReturner(otherWR.id, for: .punt, club: club))
        let qb = career.clubs[club].depth(at: .qb)[0]
        XCTAssertThrowsError(try career.setReturner(qb.id, for: .kickoff, club: club))
        XCTAssertNil(career.clubs[club].kickReturnerID)
        XCTAssertNil(career.clubs[other].puntReturnerID)
    }

    func testCoachForecastAccountsForTheSameWeeklyWorkloadAsTheNextGame() throws {
        var (career, club) = try frontOffice()
        let receivers = career.clubs[club].depth(at: .wr)
        let busy = receivers[3], rested = receivers[4]
        for i in career.clubs[club].players.indices {
            let id = career.clubs[club].players[i].id
            let value = id == busy.id ? 95.0 : id == rested.id ? 92.0 : 45.0
            career.clubs[club].players[i].skills = Skills(power: value, speed: value, technique: value,
                                                          awareness: value, hands: value, stamina: value)
        }
        var film = PlayerLine()
        film.snaps = 900
        film.specialSnaps = 0
        career.market?.lastSeason[busy.id] = film
        XCTAssertEqual(try AvailableRoster(career.clubs[club]).returner(for: .kickoff).id, busy.id)
        let fixture = try XCTUnwrap(career.matchup(for: club))
        let next = career.weeklyPlan(for: club, against: fixture.home == club ? fixture.away : fixture.home)
        XCTAssertEqual(try AvailableRoster(next.team).returner(for: .kickoff).id, rested.id)
        XCTAssertEqual(career.returnDepthCandidates(.kickoff, for: club).first?.id, rested.id)
    }

    func testExhibitionReturnsKeepTheirDateAndNeverCountAsRegularSeasonYardage() throws {
        var (career, club) = try frontOffice()
        let wr = career.clubs[club].depth(at: .wr)[0]
        var regular = PlayerLine(), camp = PlayerLine()
        var regularSplit = ReturnBreakdown(), campSplit = ReturnBreakdown()
        regularSplit.punts = ReturnLine(attempts: 13, yards: 222, touchdowns: 2)
        campSplit.punts = ReturnLine(attempts: 1, yards: 4, touchdowns: 0)
        campSplit.kickoffs = ReturnLine(attempts: 7, yards: 185, touchdowns: 0)
        regular.returnBreakdown = regularSplit
        regular.puntMuffs = PuntMuffLine(fumbles: 2, lost: 1)
        camp.returnBreakdown = campSplit
        career.market?.lastSeason[wr.id] = regular
        career.preseasonStatistics = [wr.id: camp]
        career.market?.phase = .camp
        var punts = try XCTUnwrap(career.returnDepthCandidates(.punt, for: club).first { $0.id == wr.id })
        XCTAssertTrue(punts.evidence.contains("\(career.year + 1) preseason · Punt returns · 1 for 4 yd"))
        XCTAssertTrue(punts.otherReturnEvidence?.contains("13 for 222 yd · 2 TD") == true)
        career.market?.phase = .season
        punts = try XCTUnwrap(career.returnDepthCandidates(.punt, for: club).first { $0.id == wr.id })
        XCTAssertTrue(punts.evidence.contains("13 for 222 yd · 2 TD"))
        XCTAssertTrue(punts.evidence.contains("2 muffs, 1 lost"))
        XCTAssertTrue(punts.otherReturnEvidence?.contains("\(career.year) preseason") == true)
        let kicks = try XCTUnwrap(career.returnDepthCandidates(.kickoff, for: club).first { $0.id == wr.id })
        XCTAssertTrue(kicks.evidence.contains("preseason · Kick returns · 7 for 185 yd"))
        XCTAssertNil(kicks.otherReturnEvidence)
        XCTAssertFalse(kicks.evidence.contains("muff"))
    }
}
