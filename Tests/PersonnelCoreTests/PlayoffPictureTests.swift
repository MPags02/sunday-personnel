import XCTest
@testable import PersonnelCore

final class PlayoffPictureTests: XCTestCase {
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
        // Club 2 also finishes 1–1 but never played either. The three-way group goes to differential.
        games += [game(3, 2, 6, 28, 7), game(4, 2, 7, 7, 14)]
        field = PlayoffPicture(schedule: games, conference: 0)
        XCTAssertEqual(field.tieNote(for: 2, name: name), "Division · Club 1 ahead of Club 2 on point differential.")
    }
}
