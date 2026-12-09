import Dispatch
import Foundation
@testable import PersonnelCore

func previousLookup(in career: Career, fixtures: [Fixture]) -> [Int: FilmEntry] {
    var films: [Int: FilmEntry] = [:]
    for fixture in fixtures { films[fixture.id] = career.archivedGame(for: fixture) }
    return films
}

func timeLookups(in career: Career, fixtures: [Fixture],
                 lookup: (Career, [Fixture]) -> [Int: FilmEntry]) -> (ms: Double, checksum: Int) {
    let start = DispatchTime.now().uptimeNanoseconds
    var checksum = 0
    for _ in 0..<5_000 {
        checksum += lookup(career, fixtures).values.reduce(0) { $0 + $1.homePoints }
    }
    return (Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000, checksum)
}

var career = Career(seed: 5931)
precondition(career.userClub == nil)
let year = career.year
let clubFixtures = (0..<32).map { career.regularSeason(of: $0) }
career.filmArchive = []
for archivedYear in (year - 28)..<year {
    career.year = archivedYear
    for fixture in career.schedule.prefix(30) {
        var record = GameRecord(homeID: fixture.home, awayID: fixture.away)
        record.homePoints = 17
        career.fileGame(record, fixture: fixture)
    }
}
career.year = year
for fixture in clubFixtures[0].prefix(10) {
    var record = GameRecord(homeID: fixture.home, awayID: fixture.away)
    record.homePoints = 24
    career.fileGame(record, fixture: fixture)
}
precondition(career.filmArchive?.count == 850)
for fixtures in clubFixtures {
    precondition(previousLookup(in: career, fixtures: fixtures) == career.archivedGames(for: fixtures))
}

let present = clubFixtures[0]
guard let absent = clubFixtures.first(where: { career.archivedGames(for: $0).isEmpty }) else {
    fatalError("No club without filed games")
}
for (name, fixtures) in [("10 links", present), ("no links", absent)] {
    var oldTimes: [Double] = []
    var newTimes: [Double] = []
    for round in 0..<3 {
        let old: (ms: Double, checksum: Int)
        let new: (ms: Double, checksum: Int)
        if round.isMultiple(of: 2) {
            old = timeLookups(in: career, fixtures: fixtures, lookup: previousLookup)
            new = timeLookups(in: career, fixtures: fixtures) { $0.archivedGames(for: $1) }
        } else {
            new = timeLookups(in: career, fixtures: fixtures) { $0.archivedGames(for: $1) }
            old = timeLookups(in: career, fixtures: fixtures, lookup: previousLookup)
        }
        precondition(old.checksum == new.checksum)
        oldTimes.append(old.ms)
        newTimes.append(new.ms)
    }
    print(String(format: "%@  |  %.2f ms before  |  %.2f ms after  |  per 5,000 tab reads",
                 name, oldTimes.sorted()[1], newTimes.sorted()[1]))
}
