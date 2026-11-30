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
