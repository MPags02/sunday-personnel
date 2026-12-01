import XCTest
@testable import PersonnelCore

final class ScheduleTests: XCTestCase {
    func testCalendarAcrossAllTwelveRotations() {
        for year in 0..<12 {
            let rankings = (0..<8).flatMap { division in (0..<4).map { division * 4 + (3 - $0) } }
            let fixtures = CalendarMaker.regularSeason(year: year, finish: rankings)
            XCTAssertEqual(fixtures.count, 272)
            for club in 0..<32 {
                let games = fixtures.filter { $0.includes(club) }
                let opponents = games.map { $0.home == club ? $0.away : $0.home }
                XCTAssertEqual(Set(opponents).count, 14)
                XCTAssertEqual(Set(games.map(\.week)).count, 17)
                XCTAssertTrue((8...9).contains(games.filter { $0.home == club }.count))
                for rival in (club / 4 * 4)..<(club / 4 * 4 + 4) where rival != club {
                    XCTAssertEqual(opponents.filter { $0 == rival }.count, 2)
                }
            }
        }
    }

    func testByesVaryAcrossSeasonsAndKeepFinalDivisionGames() {
        var seenByClub = Array(repeating: Set<Int>(), count: 32)
        var profiles = Set<[Int]>()
        for year in 2026...2057 {
            let finish = (0..<32).map { index in index / 4 * 4 + (index + index / 4 + year) % 4 }
            let games = CalendarMaker.regularSeason(year: year, finish: finish)
            XCTAssertEqual(games, CalendarMaker.regularSeason(year: year, finish: finish))
            XCTAssertEqual(Set(games.map(\.id)), Set(0..<272))
            XCTAssertEqual(games.map(\.week), games.map(\.week).sorted())
            var idle = Array(repeating: 0, count: 18)
            for team in 0..<32 {
                let dates = games.filter { $0.includes(team) }.map(\.week)
                let byes = Set(1...18).subtracting(dates)
                XCTAssertEqual(dates.count, 17)
                XCTAssertEqual(byes.count, 1)
                guard let bye = byes.first else { continue }
                XCTAssertTrue((5...14).contains(bye))
                idle[bye - 1] += 1
                seenByClub[team].insert(bye)
            }
            XCTAssertTrue((8...9).contains(idle.filter { $0 > 0 }.count))
            XCTAssertTrue(idle.allSatisfy { [0, 2, 4, 6].contains($0) })
            profiles.insert(idle)
            for week in 16...18 {
                let lateGames = games.filter { $0.week == week }
                XCTAssertEqual(lateGames.count, 16)
                XCTAssertTrue(lateGames.allSatisfy { $0.home / 4 == $0.away / 4 })
            }
        }
        XCTAssertGreaterThan(profiles.count, 16)
        XCTAssertTrue(seenByClub.allSatisfy { $0.count >= 5 })
    }
}
