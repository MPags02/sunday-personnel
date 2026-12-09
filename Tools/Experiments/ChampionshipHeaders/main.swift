import Dispatch
import Foundation
@testable import PersonnelCore

func previousChampionships(_ career: Career, years: [Int]) -> [Int: RecordedPlayoffGame] {
    var finals: [Int: RecordedPlayoffGame] = [:]
    for year in years {
        finals[year] = career.recordedPlayoffGames(in: year).first { $0.result.week == 22 }
    }
    return finals
}

func scores(_ finals: [Int: RecordedPlayoffGame]) -> [Int: [Int]] {
    finals.mapValues { game in
        let row = game.result
        return [row.fixture, row.home, row.away, row.homePoints, row.awayPoints]
    }
}

func time(_ table: () -> [Int: RecordedPlayoffGame]) -> (ms: Double, checksum: Int) {
    let start = DispatchTime.now().uptimeNanoseconds
    var checksum = 0
    for _ in 0..<1_000 {
        checksum += table().values.reduce(0) { $0 + $1.result.homePoints }
    }
    return (Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000, checksum)
}

for age in [1, 30] {
    var career = Career(seed: 64512)
    let currentYear = career.year
    let years = Array(currentYear..<(currentYear + age))
    let limits = age == 1 ? 305 : 850
    var film: [FilmEntry] = [], books: [PlayoffGameBook] = []
    for (index, year) in years.enumerated() {
        let count = limits / age + (index < limits % age ? 1 : 0)
        for n in 0..<(count - 1) {
            film.append(FilmEntry(year: year, week: 1 + n % 21, fixture: n, home: 0, away: 1,
                                  homePoints: 17, awayPoints: 13, plays: []))
        }
        film.append(FilmEntry(year: year, week: 22, fixture: 284, home: 1, away: 0,
                              homePoints: 20 + index % 7, awayPoints: 14, plays: []))
        var game = GameRecord(homeID: 2, awayID: 3)
        game.homePoints = 27
        game.awayPoints = 24
        let fixture = Fixture(id: 278, week: 20, home: 2, away: 3, homeScore: 27, awayScore: 24)
        guard let book = ArchivedGameBook(GameBook(game: game, clubs: career.clubs)) else {
            fatalError("Could not prepare the matching book header")
        }
        books.append(PlayoffGameBook(year: year, fixture: fixture, game: game, participants: [], book: book))
    }
    career.filmArchive = film
    career.otherPlayoffBooks = books
    let old = { previousChampionships(career, years: years) }
    let new = { career.recordedChampionships() }
    precondition(scores(old()) == scores(new()))

    var oldTimes: [Double] = [], newTimes: [Double] = []
    for round in 0..<3 {
        let before, after: (ms: Double, checksum: Int)
        if round.isMultiple(of: 2) {
            before = time(old)
            after = time(new)
        } else {
            after = time(new)
            before = time(old)
        }
        precondition(before.checksum == after.checksum)
        oldTimes.append(before.ms)
        newTimes.append(after.ms)
    }
    print(String(format: "%d seasons, %d film headers | %.2f ms before | %.2f ms after | per 1,000 table reads",
                 age, film.count, oldTimes.sorted()[1], newTimes.sorted()[1]))
}
