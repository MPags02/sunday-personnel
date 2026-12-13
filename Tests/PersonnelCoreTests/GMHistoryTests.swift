import XCTest
@testable import PersonnelCore

final class GMHistoryTests: XCTestCase {
    func testCompletedStintsTiesTitlesAndAnUnfinishedReturnToTheFirstClubStaySeparate() throws {
        var career = Career(seed: 92)
        let a = career.openings[0], b = career.openings[1]
        try career.acceptJob(a)
        let one = career.clubs[a].name, two = career.clubs[b].name
        career.staffOffice?.jobs = ["2026 · Hired by \(one).", "2027 · Dismissed by \(one) after finishing 3–13–1.",
                                    "2029 · Hired by \(two).", "2029 · Dismissed by \(two) after finishing 6–11.",
                                    "2030 · Hired by \(one)."]
        func season(_ year: Int, _ club: Int, _ wins: Int, _ ties: Int, _ champion: Int) -> SeasonFinish {
            var standings = (0..<32).map { TeamStanding(id: $0) }
            standings[club].wins = wins; standings[club].losses = 17 - wins - ties; standings[club].ties = ties
            return SeasonFinish(year: year, champion: champion, runnerUp: 31, standings: standings)
        }
        career.history = [season(2026,a,11,0,a), season(2027,a,3,1,b), season(2028,a,16,0,a), season(2029,b,6,0,a)]
        career.year = 2030
        career.schedule = [Fixture(id: 1, week: 1, home: a, away: b, homeScore: 17, awayScore: 17),
                           Fixture(id: 2, week: 19, home: a, away: b, homeScore: 28, awayScore: 3)]
        let terms = career.gmHistory.tenures
        XCTAssertEqual(terms.map(\.club), [a,b,a]); XCTAssertEqual(terms.map(\.regularSeason), ["0–0–1","6–11","14–19–1"])
        XCTAssertEqual(terms.map(\.titles), [[],[],[2026]])
        XCTAssertEqual(terms.map(\.years), ["2030–present","2029","2026–2027"])
        career.retireGM()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory); try disk.save(career)
        let archived = try disk.load(career.id).gmHistory.tenures
        XCTAssertEqual(archived.map(\.regularSeason), terms.map(\.regularSeason))
        XCTAssertEqual(archived[0].years, "2030"); XCTAssertEqual(archived[0].events.count, 2)
    }

    func testPlayoffResultsKeepFeaturedPriorityAndRepeatedFixtureNumbersAcrossTenures() throws {
        var career = Career(seed: 92)
        let previous = career.openings[0], current = career.openings[1]
        try career.acceptJob(current)
        let year = career.year
        let previousName = career.clubs[previous].name, currentName = career.clubs[current].name
        career.staffOffice?.jobs = ["\(year) · Hired by \(previousName).",
                                    "\(year) · Dismissed by \(previousName) after finishing 14–3.",
                                    "\(year + 1) · Hired by \(currentName)."]
        let outsiders = try XCTUnwrap(career.clubs.indices.first { $0 != previous && $0 != current })
        let runnerUp = try XCTUnwrap(career.clubs.indices.last { $0 != previous && $0 != current && $0 != outsiders })
        func season(_ date: Int, club: Int) -> SeasonFinish {
            var standings = career.clubs.indices.map { TeamStanding(id: $0) }
            standings[club].wins = 14
            standings[club].losses = 3
            return SeasonFinish(year: date, champion: outsiders, runnerUp: runnerUp, standings: standings)
        }
        career.history = [season(year, club: previous), season(year + 1, club: current), season(year + 2, club: current)]
        career.year = year + 3
        career.schedule = []

        func losingBox(in date: Int, home: Int) throws -> PlayoffGameBook {
            var game = GameRecord(homeID: home, awayID: outsiders)
            game.homePoints = 17
            game.awayPoints = 24
            let fixture = Fixture(id: 272, week: 19, home: home, away: outsiders, homeScore: 17, awayScore: 24)
            let book = try XCTUnwrap(ArchivedGameBook(GameBook(game: game, clubs: career.clubs)))
            return PlayoffGameBook(year: date, fixture: fixture, game: game, participants: [], book: book)
        }
        career.filmArchive = [
            FilmEntry(year: year, week: 19, fixture: 272, home: previous, away: outsiders,
                      homePoints: 24, awayPoints: 17, plays: []),
            FilmEntry(year: year + 1, week: 20, fixture: 278, home: outsiders, away: current,
                      homePoints: 21, awayPoints: 21, plays: []),
            FilmEntry(year: year + 2, week: 18, fixture: 271, home: current, away: outsiders,
                      homePoints: 0, awayPoints: 49, plays: []),
        ]
        career.otherPlayoffBooks = [try losingBox(in: year + 1, home: current), try losingBox(in: year, home: previous)]

        let history = career.gmHistory
        XCTAssertEqual(history.tenures.map(\.club), [current, previous])
        XCTAssertEqual(history.tenures.map(\.playoffWins), [0, 1])
        XCTAssertEqual(history.tenures.map(\.playoffLosses), [1, 0])
        XCTAssertEqual(history.tenures[0].seasons.map(\.result), ["Made the playoffs", "Lost in the wild card"])
        XCTAssertEqual(history.tenures[1].seasons.map(\.result), ["Made the playoffs"])
        XCTAssertEqual(career.recordedPlayoffGames(in: year + 1).map { $0.result.fixture }, [278, 272])
    }

    func testNewJobAndUnknownHistoricalGapsDoNotClaimAnotherClubsResults() throws {
        var career = Career(seed: 12)
        let old = career.openings[0], current = career.openings[1]
        try career.acceptJob(current)
        let first = career.gmHistory.tenures[0]
        XCTAssertEqual(first.regularSeason, "No games played")
        career.staffOffice?.jobs.insert("2022 · Hired by \(career.clubs[old].name).", at: 0)
        career.staffOffice?.jobs.append("Earlier front-office notice.")
        let incomplete = career.gmHistory
        XCTAssertEqual(incomplete.tenures[1].regularSeason, "No record on file")
        XCTAssertEqual(incomplete.tenures[1].years, "2022 · exit unrecorded")
        XCTAssertEqual(incomplete.otherEvents, ["Earlier front-office notice."])
    }
}
