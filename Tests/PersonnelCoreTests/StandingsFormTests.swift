import XCTest
@testable import PersonnelCore

final class StandingsFormTests: XCTestCase {
    private func schedule(openFromWeek: Int = 19, seed: UInt64 = 902) -> [Fixture] {
        var games = CalendarMaker.regularSeason(year: 2026, finish: Array(0..<32))
        var rng = RandomSource(seed: seed)
        for i in games.indices where games[i].week < openFromWeek {
            games[i].homeScore = rng.integer(3...41) + (games[i].home % 4) * 3
            // One game in twelve ends level, so ties reach every count.
            games[i].awayScore = rng.integer(0...11) == 0 ? games[i].homeScore : rng.integer(3...41) + (games[i].away % 4) * 3
        }
        return games
    }

    func testFormsAgreeWithTheStandingsAndTheSchedule() {
        let games = schedule(openFromWeek: 15)
        let table = Standings.table(games)
        let forms = Standings.forms(games)
        XCTAssertEqual(forms.count, 32)
        for club in 0..<32 {
            let form = forms[club], row = table[club]
            XCTAssertEqual(form.results.filter { $0 == .win }.count, row.wins)
            XCTAssertEqual(form.results.filter { $0 == .loss }.count, row.losses)
            XCTAssertEqual(form.results.filter { $0 == .tie }.count, row.ties)
            let played = games.filter { $0.played && $0.includes(club) }
            let division = played.filter { ($0.home == club ? $0.away : $0.home) / 4 == club / 4 }
            let conference = played.filter { ($0.home == club ? $0.away : $0.home) / 16 == club / 16 }
            XCTAssertEqual(form.division.wins + form.division.losses + form.division.ties, division.count)
            XCTAssertEqual(form.conference.wins + form.conference.losses + form.conference.ties, conference.count)
            XCTAssertEqual(form.division.wins, division.filter { $0.winner == club }.count)
            XCTAssertEqual(form.conference.wins, conference.filter { $0.winner == club }.count)
            XCTAssertLessThanOrEqual(form.lastFive.count, 5)
            XCTAssertEqual(form.lastFive, Array(form.results.suffix(5)))
            let streak = try! XCTUnwrap(form.streak)
            XCTAssertEqual(streak.result, form.results.last)
            XCTAssertTrue(form.results.suffix(streak.count).allSatisfy { $0 == streak.result })
            if form.results.count > streak.count {
                XCTAssertNotEqual(form.results[form.results.count - streak.count - 1], streak.result)
            }
        }
        // Every division game gives one club a win and the other a loss, or both a tie.
        XCTAssertEqual(forms.reduce(0) { $0 + $1.division.wins }, forms.reduce(0) { $0 + $1.division.losses })
        XCTAssertEqual(forms.reduce(0) { $0 + $1.conference.wins }, forms.reduce(0) { $0 + $1.conference.losses })
    }

    func testAnUnplayedSeasonHasNoFormAndNoRace() {
        let games = schedule(openFromWeek: 1)
        XCTAssertTrue(Standings.forms(games).allSatisfy { $0.results.isEmpty && $0.streak == nil && $0.streakLabel == nil })
        let field = PlayoffPicture(schedule: games, conference: 0)
        XCTAssertNil(field.lineWins)
        XCTAssertEqual(field.race.count, 16)
        XCTAssertTrue(field.race.allSatisfy { $0.status == .notStarted && $0.gamesLeft == 17 })
    }

    func testTheRaceMeasuresEveryClubAgainstThePlayoffLine() {
        for seed: UInt64 in [902, 77, 4410] {
            let games = schedule(openFromWeek: 15, seed: seed)
            let table = Standings.table(games)
            for conference in 0..<2 {
                let field = PlayoffPicture(schedule: games, conference: conference)
                let race = field.race
                XCTAssertFalse(field.isFinal)
                XCTAssertEqual(race.map(\.club), field.order)
                XCTAssertEqual(race.map(\.place), Array(1...16))
                XCTAssertEqual(Array(race.prefix(7).map(\.club)), field.seeds)
                let line = table[field.order[6]], first = table[field.order[7]]
                XCTAssertEqual(field.lineWins, Double(2 * line.wins + line.ties) / 2)
                for entry in race {
                    let row = table[entry.club]
                    XCTAssertEqual(entry.wins + entry.losses + entry.ties + entry.gamesLeft, 17)
                    XCTAssertEqual([entry.wins, entry.losses, entry.ties], [row.wins, row.losses, row.ties])
                    switch entry.status {
                    case .clinchedBye: XCTAssertEqual(field.guaranteed(entry.club), .bye)
                    case .clinchedDivision: XCTAssertEqual(field.guaranteed(entry.club), .division)
                    case .clinchedBerth: XCTAssertEqual(field.guaranteed(entry.club), .berth)
                    case .eliminated: XCTAssertEqual(field.guaranteed(entry.club), .out)
                    case let .ahead(halfGames):
                        XCTAssertLessThanOrEqual(entry.place, 7)
                        XCTAssertNil(field.guaranteed(entry.club))
                        XCTAssertEqual(halfGames, (row.wins - first.wins) + (first.losses - row.losses))
                        XCTAssertGreaterThan(halfGames, 0)
                    case let .behind(halfGames):
                        XCTAssertGreaterThan(entry.place, 7)
                        XCTAssertNil(field.guaranteed(entry.club))
                        XCTAssertEqual(halfGames, (line.wins - row.wins) + (row.losses - line.losses))
                        XCTAssertGreaterThan(halfGames, 0)
                    case .level: XCTAssertNil(field.guaranteed(entry.club))
                    case .inField, .missed, .notStarted: XCTFail("The regular season is still open.")
                    }
                }
            }
        }
    }

    func testAFinishedSeasonSplitsTheConferenceIntoTheFieldAndTheRest() {
        let games = schedule()
        for conference in 0..<2 {
            let field = PlayoffPicture(schedule: games, conference: conference)
            XCTAssertTrue(field.isFinal)
            XCTAssertEqual(field.race.filter { $0.status == .inField }.map(\.club), field.seeds)
            XCTAssertEqual(field.race.filter { $0.status == .missed }.count, 9)
            XCTAssertTrue(field.race.allSatisfy { $0.gamesLeft == 0 })
        }
    }
}
