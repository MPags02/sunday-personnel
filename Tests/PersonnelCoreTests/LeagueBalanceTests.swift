import XCTest
@testable import PersonnelCore

final class LeagueBalanceTests: XCTestCase {
    func testSeasonProducesCompetitiveFootball() throws {
        var source = RandomSource(seed: 1947)
        let clubs = (0..<32).map { id in
            RosterFactory.club(id: id, name: "Club \(id)", firstPlayerID: id * 100, random: &source)
        }
        let schedule = CalendarMaker.regularSeason(year: 0, finish: Array(0..<32))
        var points = 0, attempts = 0, catches = 0, passYards = 0, sacks = 0, carries = 0, rushing = 0
        for fixture in schedule {
            var game = try FootballGame(home: clubs[fixture.home], away: clubs[fixture.away], seed: source.next())
            let result = game.finish()
            points += result.homePoints + result.awayPoints
            for line in result.players.values {
                attempts += line.attempts
                catches += line.completions
                passYards += line.passYards
                sacks += line.sacksTaken
                carries += line.rushes
                rushing += line.rushYards
            }
        }
        let scoring = Double(points) / Double(schedule.count * 2)
        let completion = Double(catches) / Double(attempts)
        let air = Double(passYards) / Double(attempts)
        let ground = Double(rushing) / Double(carries)
        let sackRate = Double(sacks) / Double(attempts + sacks)
        print("League sample: points/team \(scoring), completion \(completion), pass yards/attempt \(air), rush yards/carry \(ground), sack rate \(sackRate)")
        XCTAssertTrue((16...32).contains(scoring), "points/team \(scoring)")
        XCTAssertTrue((0.53...0.75).contains(completion), "completion \(completion)")
        XCTAssertTrue((5...9).contains(air), "yards/attempt \(air)")
        XCTAssertTrue((3.1...5.7).contains(ground), "yards/carry \(ground)")
        XCTAssertTrue((0.025...0.13).contains(sackRate), "sack rate \(sackRate)")
    }
}
