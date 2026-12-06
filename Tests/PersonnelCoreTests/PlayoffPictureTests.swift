import XCTest
@testable import PersonnelCore

final class PlayoffPictureTests: XCTestCase {
    func testCustomCalendarControlsThePlayoffRaceAndFinal() throws {
        for weeks in [4, 24] {
            let schedule = CalendarMaker.regularSeason(year: 2028, finish: Array(0..<32), gamesPerClub: weeks)
            let played = schedule.map { fixture in
                Fixture(id: fixture.id, week: fixture.week, home: fixture.home, away: fixture.away, homeScore: 24, awayScore: 10)
            }
            let race = PlayoffPicture(schedule: Array(played.dropLast()) + [try XCTUnwrap(schedule.last)],
                                      conference: 0, regularSeasonWeeks: weeks)
            XCTAssertEqual(race.title, "Playoff race")

            let field = PlayoffPicture(schedule: played, conference: 0, regularSeasonWeeks: weeks)
            let contender = try XCTUnwrap(field.seeds.first)
            let bye = field.status(for: contender, entering: weeks + 1) { "Club \($0)" }
            XCTAssertTrue(bye.contains("Wild-card bye"))
            let final = Fixture(id: played.count, week: weeks + 4, home: contender, away: 16, homeScore: 24, awayScore: 10)
            let completed = PlayoffPicture(schedule: played + [final], conference: 0, regularSeasonWeeks: weeks)
            XCTAssertEqual(completed.title, "Playoff field")
            XCTAssertEqual(completed.record(for: contender), field.record(for: contender))
            XCTAssertEqual(completed.status(for: contender, entering: weeks + 5) { "Club \($0)" }, "#1 · League champion")
        }
    }

    func testDivisionClinchHonorsTheDecidedSeriesAndKeepsOpenTiebreaksProjected() {
        func picture(series: [Int], rematch: Bool = false, third: Bool = false) -> PlayoffPicture {
            var games: [Fixture] = []
            func game(_ home: Int, _ away: Int, _ homePoints: Int?, _ awayPoints: Int?) {
                games.append(Fixture(id: games.count, week: homePoints == nil ? 18 : 17,
                                     home: home, away: away, homeScore: homePoints, awayScore: awayPoints))
            }
            // Make each arm enter the last week with three wins for 0 and two for 1.
            for winner in series { game(0, 1, winner == 0 ? 24 : 10, winner == 0 ? 10 : 24) }
            for _ in 0..<(3 - series.filter { $0 == 0 }.count) { game(0, 4, 17, 7) }
            for _ in 0..<(2 - series.filter { $0 == 1 }.count) { game(1, 5, 20, 3) }
            if third {
                game(2, 6, 20, 7)
                game(2, 7, 24, 7)
            }
            if rematch {
                game(0, 1, nil, nil)
                game(2, 3, nil, nil)
            } else {
                game(0, 3, nil, nil)
                game(1, 2, nil, nil)
            }
            return PlayoffPicture(schedule: games, conference: 0)
        }
        XCTAssertEqual(picture(series: [0, 0]).guaranteed(0), .division)
        XCTAssertNotEqual(picture(series: [0, 1]).guaranteed(0), .division)
        XCTAssertNotEqual(picture(series: [0], rematch: true).guaranteed(0), .division)
        XCTAssertNotEqual(picture(series: [0, 0], third: true).guaranteed(0), .division)
    }

    func testHalfWinsAndAnUnplayedGameInHandChangeTheDivisionCeilingInEachConference() {
        for offset in [0,16] {
            func game(_ home: Int, _ away: Int, _ h: Int?, _ a: Int?, week: Int = 17) -> Fixture {
                Fixture(id: week * 100 + home * 8 + away, week: week, home: offset + home, away: offset + away,
                        homeScore: h, awayScore: a)
            }
            // A win and a tie decide the completed head-to-head series. The rivals are
            // 2-1-1 and 1-2-1, with one game left apiece and a one-win standings gap.
            let complete = [game(0,1,13,13,week:1), game(1,0,13,14,week:2),
                            game(0,4,27,17,week:3), game(0,5,7,21,week:4),
                            game(1,6,14,13,week:3), game(1,7,13,20,week:4)]
            let finale = [game(0,3,nil,nil,week:18), game(1,2,nil,nil,week:18)]
            let field = PlayoffPicture(schedule: complete + finale, conference: offset / 16)
            XCTAssertEqual(field.guaranteed(offset), .division)
            // After a staggered bye, the second club has one extra unplayed game. It can
            // go one win clear without using head-to-head, even with the series settled.
            let extra = game(1,7,nil,nil,week:16)
            let beforeMakeup = PlayoffPicture(schedule: Array(complete.dropLast()) + [extra] + finale,
                                              conference: offset / 16)
            XCTAssertNotEqual(beforeMakeup.guaranteed(offset), .division)
            XCTAssertNotEqual(beforeMakeup.guaranteed(offset), .bye)
        }
    }

    private func completedSchedule() -> [Fixture] {
        var games = CalendarMaker.regularSeason(year: 2026, finish: Array(0..<32))
        var rng = RandomSource(seed: 415)
        for i in games.indices {
            games[i].homeScore = rng.integer(3...41) + (games[i].home % 4) * 4
            games[i].awayScore = rng.integer(3...41) + (games[i].away % 4) * 4
        }
        return games
    }

    func testClinchBoundsSurviveEveryCombinationOfWinsLossesAndTiesInFourRemainingGames() {
        var games = completedSchedule()
        let remaining = Array(games.indices.filter { games[$0].week == 18 }.prefix(4))
        for index in remaining { games[index].homeScore = nil; games[index].awayScore = nil }
        let guarantees = (0..<2).map { PlayoffPicture(schedule: games, conference: $0) }
        let actualGuarantees = (0..<32).compactMap { guarantees[$0 / 16].guaranteed($0) }
        XCTAssertTrue(actualGuarantees.contains(.out))
        XCTAssertTrue(actualGuarantees.contains(.division))
        XCTAssertTrue(actualGuarantees.contains(.berth))
        for scenario in 0..<81 {
            var outcomes = scenario
            for index in remaining {
                games[index].awayScore = 24
                games[index].homeScore = [12, 24, 37][outcomes % 3]
                outcomes /= 3
            }
            let table = Standings.table(games)
            for conf in 0..<2 {
                let seeds = Standings.seeds(table, conference: conf)
                for id in guarantees[conf].order {
                    switch guarantees[conf].guaranteed(id) {
                    case .bye: XCTAssertEqual(id, seeds.first)
                    case .division: XCTAssertTrue(seeds.prefix(4).contains(id))
                    case .berth: XCTAssertTrue(seeds.contains(id))
                    case .out: XCTAssertFalse(seeds.contains(id))
                    case nil: break
                    }
                }
            }
        }
    }

    func testByeMissedFieldAndLaterLossAreDifferentAndHistoricallyDated() throws {
        var schedule = completedSchedule()
        let original = PlayoffPicture(schedule: schedule, conference: 0)
        let top = original.seeds[0], seventh = original.seeds[6], outside = original.order[7]
        let name: (Int) -> String = { "Club \($0)" }
        XCTAssertTrue(original.status(for: outside, entering: 19, name: name).contains("Missed playoffs"))
        XCTAssertEqual(original.status(for: top, entering: 19, name: name), "#1 seed · Wild-card bye · Hosts next round")
        XCTAssertEqual(original.status(for: seventh, entering: 19, name: name), "#7 wild card")
        schedule.append(Fixture(id: 275, week: 20, home: top, away: seventh, homeScore: 10, awayScore: 13))
        let later = PlayoffPicture(schedule: schedule, conference: 0)
        XCTAssertTrue(later.status(for: top, entering: 19, name: name).contains("bye"))
        XCTAssertEqual(later.status(for: top, entering: 21, name: name), "#1 · Lost division playoffs 10–13 to Club \(seventh)")
        XCTAssertEqual(later.seededName(seventh, name: name), "#7 Club \(seventh)")
        XCTAssertEqual(later.seeds, original.seeds)
    }

    func testTieExplanationUsesTheActualComparablePool() {
        func game(_ id: Int, _ home: Int, _ away: Int, _ h: Int, _ a: Int) -> Fixture {
            Fixture(id: id, week: 1, home: home, away: away, homeScore: h, awayScore: a)
        }
        let name: (Int) -> String = { "Club \($0)" }
        // Clubs 0 and 1 finish 1–1. Club 0 won their meeting despite a worse differential.
        var games = [game(0, 0, 1, 20, 17), game(1, 0, 4, 7, 35), game(2, 1, 5, 35, 7)]
        var field = PlayoffPicture(schedule: games, conference: 0)
        XCTAssertEqual(field.tieNote(for: 1, name: name), "Division · Club 0 ahead of Club 1 on head-to-head.")
        // Club 2 also finishes 1–1 but never played either, so head-to-head cannot apply to the
        // three-way group. Club 0's division win puts it first; Club 2 has no division games.
        games += [game(3, 2, 6, 28, 7), game(4, 2, 7, 7, 14)]
        field = PlayoffPicture(schedule: games, conference: 0)
        XCTAssertEqual(field.tieNote(for: 2, name: name), "Division · Club 0 ahead of Club 2 on division record.")
        XCTAssertEqual(field.tieNote(for: 1, name: name), "Division · Club 2 ahead of Club 1 on division record.")
    }
}
