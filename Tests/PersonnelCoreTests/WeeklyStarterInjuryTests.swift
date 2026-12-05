import XCTest
@testable import PersonnelCore

final class WeeklyStarterInjuryTests: XCTestCase {
    private func record(_ player: Athlete, weeks: Int, club: Int, game: inout Career) {
        var play = PlayEvent(id: player.id, quarter: 2, seconds: 260, offenseID: club, down: 2,
                             toGo: 6, spot: 40, kind: .run, yards: 2)
        play.injuredID = player.id
        play.recoveryWeeks = weeks
        game.recordInjury(play, home: club, away: (club + 1) % 32, preseason: false)
    }

    func testUsesTheStartingJobsAtKickoffAndDropsHandledOrExpiredInjuries() throws {
        var game = Career(seed: 26902)
        let club = game.openings[2]
        try game.acceptJob(club)
        game.week = 8
        let qbs = game.clubs[club].depth(at: .qb)
        let backs = game.clubs[club].depth(at: .rb)
        let original = qbs[0], fillIn = qbs[1], back = backs[0], reserve = backs.last!
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == original.id })
        game.clubs[club].players[index].weeksOut = 5 // QB2 is the healthy starter in Week 8.
        record(fillIn, weeks: 3, club: club, game: &game)
        record(back, weeks: 1, club: club, game: &game)
        record(reserve, weeks: 4, club: club, game: &game)
        game.updateAvailability([fillIn.id: 3, back.id: 1, reserve.id: 4])
        game.week = 9
        game.moveOnDepthChart(reserve.id, to: 0, for: club)
        XCTAssertEqual(Set(game.weeklyStarterInjuries(for: club)!.players.map(\.id)), [fillIn.id, back.id])
        XCTAssertEqual(game.weeklyStarterInjuries(for: club)?.title, "2 starters injured")

        try game.placeOnIR(fillIn.id)
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertEqual(reopened.weeklyStarterInjuries(for: club)?.title, "RB \(back.name) · \(reopened.marketLine(for: back, observer: club).overall) · Out 1 week")
        game.updateAvailability([:])
        XCTAssertNil(game.weeklyStarterInjuries(for: club))
        game.week += 1
        XCTAssertNil(game.weeklyStarterInjuries(for: club))
    }

    func testHistoricalStopsRemainUsefulAndDoNotDuplicateTheOfficeReport() throws {
        var game = Career(seed: 26901)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.week = 6
        let starter = game.clubs[club].depth(at: .rb)[0]
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == starter.id })
        game.clubs[club].players[index].weeksOut = 7
        XCTAssertNil(game.weeklyStarterInjuries(for: club))
        let deadline = CalendarEvent(.deadline, "Test deadline")
        let injury = CalendarEvent(.injury, "Saved injury", player: starter.id)
        game.calendarEvents = [deadline, injury]
        XCTAssertEqual(game.weeklyStarterInjuries(for: club)?.players.map(\.id), [starter.id])
        XCTAssertEqual(game.officeCalendarEvents, [deadline])
        XCTAssertEqual(game.calendarEvents, [deadline, injury])
        game.market?.phase = .retention
        XCTAssertNil(game.weeklyStarterInjuries(for: club))
        XCTAssertEqual(game.officeCalendarEvents, [deadline, injury])
    }
}
