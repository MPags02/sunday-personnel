import XCTest
@testable import PersonnelCore

final class CoordinatorCallRecordTests: XCTestCase {
    func testEachCoordinatorKeepsOnlyHisOwnGamesIncludingAReturnToTheClub() throws {
        var career = Career(seed: 76_121)
        let club = career.openings[2]
        try career.acceptJob(club)
        let options = try XCTUnwrap(career.staffOffice).candidates
        let curtis = try XCTUnwrap(options.first { $0.name == "Axel Curtis" })
        let akins = try XCTUnwrap(options.first { $0.name == "Isaiah Akins" })
        try career.hire(curtis.id, for: .defense)
        try career.advanceWeek()
        let book = try XCTUnwrap(career.latestGame)
        for team in [book.homeID, book.awayID] {
            let coach = try XCTUnwrap(career.staffMember(.defense, club: team))
            let record = try XCTUnwrap(coach.defensiveCallRecords?.first)
            let live = book.events.filter { play in
                play.offenseID != team && play.personnel != nil && play.spike != true
                    && [.run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .abortedSnap].contains(play.kind)
            }
            XCTAssertEqual(record.calls.snaps, live.count)
            XCTAssertEqual(record.calls.nickel, live.filter { $0.personnel?.nickel == true && $0.personnel?.dimeBack == nil }.count)
            XCTAssertEqual(record.calls.dime?.observed, live.count)
            XCTAssertEqual(record.calls.dime?.plays, live.filter { $0.personnel?.dimeBack != nil }.count)
            XCTAssertEqual(record.calls.dropbacks, live.compactMap(\.pass).count)
            XCTAssertEqual(record.calls.blitzes, live.filter { $0.pass?.blitz != nil }.count)
        }
        try career.advanceWeek()
        try career.hire(akins.id, for: .defense)
        try career.advanceWeek()
        try career.hire(curtis.id, for: .defense)
        try career.advanceWeek()

        let loaded = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(career))
        let current = try XCTUnwrap(loaded.staffMember(.defense, club: club))
        let prior = try XCTUnwrap(loaded.staffOffice?.candidates.first { $0.id == akins.id })
        XCTAssertEqual(current.defensiveCallRecords?.map(\.games), [2, 1])
        XCTAssertEqual(current.defensiveCallRecords?.map(\.firstWeek), [1, 4])
        XCTAssertEqual(prior.defensiveCallRecords?.map(\.games), [1])
        XCTAssertEqual(prior.defensiveCallRecords?.first?.firstWeek, 3)
        XCTAssertTrue(loaded.recordedDefense(for: current)[0].contains("W4 · 1 charted game"))
        XCTAssertTrue(loaded.recordedDefense(for: current)[1].contains("W1–2 · 2 charted games"))
        XCTAssertTrue(loaded.recordedDefense(for: prior)[0].contains("W3 · 1 charted game"))
        XCTAssertTrue(loaded.recordedDefense(for: curtis).isEmpty)
        let beforePostseason = loaded.staffOffice
        var front = try XCTUnwrap(beforePostseason)
        let playoff = Fixture(id: 982, week: 19, home: book.homeID, away: book.awayID, homeScore: 24, awayScore: 20)
        front.creditRegularSeasonGame(playoff, year: loaded.year, game: book)
        XCTAssertEqual(front, beforePostseason)
    }

    func testOnlyPlayedDefensiveAssignmentsCanAddToTheSample() throws {
        var game = Career(seed: 122)
        try game.acceptJob(game.openings[0])
        try game.advanceWeek()
        let book = try XCTUnwrap(game.latestGame)
        var play = try XCTUnwrap(book.events.first { $0.personnel != nil && $0.pass?.blitz != nil })
        var calls = DefensiveCalls()
        for kind: PlayKind in [.kneel, .punt, .kickoff, .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty] {
            play.kind = kind
            calls.record(play)
        }
        play.kind = .incompletion
        play.spike = true
        calls.record(play)
        XCTAssertEqual(calls, DefensiveCalls())
        play.spike = nil
        calls.record(play)
        XCTAssertEqual(calls.snaps, 1)
        XCTAssertEqual(calls.dropbacks, 1)
        XCTAssertEqual(calls.blitzes, 1)
        play.personnel = nil
        calls.record(play)
        XCTAssertEqual(calls.snaps, 1)
    }
}
