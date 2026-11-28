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
}
