import Foundation
import XCTest
@testable import PersonnelCore

final class OffensiveCallFilmTests: XCTestCase {
    private func playedGame(_ league: Career, _ fixture: Fixture) throws -> GameRecord {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        var match = try FootballGame(home: home, away: away, seed: UInt64(fixture.id) &* 7_919 &+ 11)
        return match.finish()
    }

    func testFilmChartsEachOffensesCompletedCallsAndAgesThemAtANewSeason() throws {
        var league = Career(seed: 51_832)
        try league.acceptJob(league.openings[0])
        let fixture = try XCTUnwrap(league.schedule.first { $0.week == 1 })
        let game = try playedGame(league, fixture)
        XCTAssertNil(league.passingDownRead(of: fixture.home))
        // A played league week files every game's calls.
        var played = league
        try played.advanceWeek()
        XCTAssertEqual(played.callFilm?.count, 32)
        league.fileCallFilm(game, year: league.year)
        for club in [fixture.home, fixture.away] {
            let charted = game.events.filter { $0.offenseID == club }.compactMap(OffensiveCallFilm.charts)
            let film = try XCTUnwrap(league.callFilm?[club])
            XCTAssertEqual(film.calls.values.reduce(0) { $0 + $1.plays }, charted.count)
            XCTAssertEqual(film.calls.values.reduce(0) { $0 + $1.passes }, charted.filter(\.pass).count)
            XCTAssertGreaterThan(charted.count, 30)
        }
        // Kneels, kicks, penalties, the goal lines and the end-of-half clock are not tendencies.
        for play in game.events where OffensiveCallFilm.charts(play) != nil {
            XCTAssertTrue((10...94).contains(play.spot))
            XCTAssertFalse([.kneel, .punt, .kickoff, .fieldGoal, .offensivePenalty, .defensivePenalty].contains(play.kind))
            XCTAssertFalse(play.quarter >= 4 && play.seconds <= 300)
        }
        let before = try XCTUnwrap(league.callFilm?[fixture.home])
        league.fileCallFilm(game, year: league.year + 1)
        let next = try XCTUnwrap(league.callFilm?[fixture.home])
        XCTAssertEqual(next.prior, before.calls)
        XCTAssertEqual(next.year, league.year + 1)
        // Saved and reopened, the film is unchanged; a career saved before it reopens with none.
        let data = try PropertyListEncoder().encode(league)
        XCTAssertEqual(try PropertyListDecoder().decode(Career.self, from: data).callFilm, league.callFilm)
        var legacy = league
        legacy.callFilm = nil
        XCTAssertNil(try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(legacy)).passingDownRead(of: fixture.home))
    }

    func testTheReadFollowsAnOffensesFilmAndShrinksASmallSampleTowardTheLeague() {
        var league = Career(seed: 51_832)
        let year = league.year
        let longTwoEnd = OffensiveCallFilm.situation(down: 2, distance: 10, twoTightEnds: true)
        let firstTwoEnd = OffensiveCallFilm.firstDown(twoTightEnds: true)
        typealias Count = OffensiveCallFilm.Count
        var films: [Int: OffensiveCallFilm] = [:]
        for club in 0..<32 {
            films[club] = OffensiveCallFilm(year: year, calls: [firstTwoEnd: Count(passes: 50, plays: 100), longTwoEnd: Count(passes: 60, plays: 100)])
        }
        films[1]?.calls[longTwoEnd] = Count(passes: 90, plays: 100)
        films[2]?.calls[longTwoEnd] = Count(passes: 20, plays: 100)
        films[3]?.calls[longTwoEnd] = Count(passes: 4, plays: 4)
        league.callFilm = films
        let usual = try! XCTUnwrap(league.passingDownRead(of: 0)?[longTwoEnd])
        let thrower = try! XCTUnwrap(league.passingDownRead(of: 1)?[longTwoEnd])
        let runner = try! XCTUnwrap(league.passingDownRead(of: 2)?[longTwoEnd])
        let fewSnaps = try! XCTUnwrap(league.passingDownRead(of: 3)?[longTwoEnd])
        XCTAssertGreaterThan(thrower, usual)
        XCTAssertLessThan(runner, usual)
        // Four passes in four snaps move the read only a little.
        XCTAssertGreaterThan(fewSnaps, usual)
        XCTAssertLessThan(fewSnaps - usual, (thrower - usual) / 2)
        XCTAssertEqual(league.passingDownRead(of: 0)?[firstTwoEnd] ?? 0, 1, accuracy: 0.01)
    }

    func testOnALongDownTheSubPackageFollowsTheReadAndFirstDownDoesNot() throws {
        let clubs = Career(seed: 51_832).clubs
        let attackers = try AvailableRoster(clubs[0])
        let heavy = attackers.offensiveUnit(twoEnds: true, wear: [:])
        let wide = attackers.offensiveUnit(twoEnds: false, wear: [:])
        var staff = clubs[1].plan
        staff.nickelRate = 0.55
        func rate(_ unit: [Athlete], _ down: Int, _ distance: Int, read: Double?) -> Double {
            var plan = staff
            if let read {
                plan.opponentPassingDowns = Dictionary(uniqueKeysWithValues: (0..<20).map { ($0, read) })
            }
            return plan.nickelRate(against: unit, quarter: 1, seconds: 600, margin: 0, down: down, distance: distance, spot: 40)
        }
        for unit in [heavy, wide] {
            // Without film the staff keeps its usual long-down adjustment.
            XCTAssertEqual(rate(unit, 2, 10, read: 1), rate(unit, 2, 10, read: nil), accuracy: 1e-12)
            XCTAssertGreaterThan(rate(unit, 2, 10, read: 1.4), rate(unit, 2, 10, read: 1))
            XCTAssertLessThan(rate(unit, 2, 10, read: 0.7), rate(unit, 2, 10, read: 1))
            XCTAssertEqual(rate(unit, 1, 10, read: 1.4), rate(unit, 1, 10, read: nil), accuracy: 1e-12)
            XCTAssertEqual(rate(unit, 2, 5, read: 1.4), rate(unit, 2, 5, read: nil), accuracy: 1e-12)
        }
        XCTAssertEqual(rate(heavy, 2, 10, read: 1.4) - rate(heavy, 2, 10, read: 1), 0.15 * 0.4, accuracy: 1e-9)
    }
}
