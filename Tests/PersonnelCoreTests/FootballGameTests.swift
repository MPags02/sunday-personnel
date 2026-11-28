import XCTest
@testable import PersonnelCore

final class FootballGameTests: XCTestCase {
    private func clubs() -> (GameClub, GameClub) {
        var source = RandomSource(seed: 12)
        let home = RosterFactory.club(id: 0, name: "Lake City", firstPlayerID: 1, random: &source)
        let away = RosterFactory.club(id: 1, name: "Copper Bay", firstPlayerID: 101, random: &source)
        return (home, away)
    }

    func testWatchingAndFastSimPlayTheSameGame() throws {
        let (home, away) = clubs()
        var watch = try FootballGame(home: home, away: away, seed: 193)
        var fast = watch
        var watched: [PlayEvent] = []
        while let event = watch.advance() { watched.append(event) }
        let result = fast.finish()
        XCTAssertTrue(result.final)
        XCTAssertEqual(watched, result.events)
        XCTAssertEqual(result, watch.record)
        XCTAssertNil(fast.advance())
        XCTAssertEqual(watched.map(\.id), Array(watched.indices))
    }

    func testFullGameAccountingAndClockAcrossSeasons() throws {
        let (home, away) = clubs()
        var gamesInOvertime = 0
        var points = 0
        var totalSnaps = 0
        var observed: Set<PlayKind> = []
        for seed in 0..<160 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed), playoff: true)
            let result = game.finish()
            XCTAssertNotEqual(result.homePoints, result.awayPoints)
            let plays = result.events
            if plays.contains(where: { $0.quarter >= 5 }) { gamesInOvertime += 1 }
            XCTAssertEqual(result.homePoints, plays.filter { $0.scoringTeam == home.id }.reduce(0) { $0 + $1.points })
            XCTAssertEqual(result.awayPoints, plays.filter { $0.scoringTeam == away.id }.reduce(0) { $0 + $1.points })
            let passingYards = plays.filter { $0.kind == .completion }.reduce(0) { $0 + $1.yards }
            XCTAssertEqual(passingYards, result.players.values.reduce(0) { $0 + $1.passYards })
            XCTAssertEqual(passingYards, result.players.values.reduce(0) { $0 + $1.receivingYards })
            for snap in plays {
                observed.insert(snap.kind)
                XCTAssertTrue((1...4).contains(snap.down))
                XCTAssertTrue((1...99).contains(snap.spot))
                XCTAssertGreaterThan(snap.toGo, 0)
                XCTAssertLessThanOrEqual(snap.spot + snap.toGo, 100)
                if !snap.offensiveUnit.isEmpty {
                    XCTAssertEqual(Set(snap.offensiveUnit + snap.defensiveUnit).count, 22)
                }
            }
            for (prior, next) in zip(plays, plays.dropFirst()) where prior.quarter == next.quarter {
                XCTAssertLessThan(next.seconds, prior.seconds)
            }
            points += result.homePoints + result.awayPoints
            totalSnaps += plays.count
        }
        print("160 playoff fixtures: \(gamesInOvertime) overtime, \(Double(points) / 320) points/team, \(Double(totalSnaps) / 160) events/game")
        XCTAssertGreaterThan(gamesInOvertime, 0)
        XCTAssertTrue(observed.isSuperset(of: [.punt, .fieldGoal, .missedKick, .interception, .fumble,
                                               .defensivePenalty, .offensivePenalty, .scramble, .kneel, .sack]))
    }

    func testGMDepthOrderAndInjurySubstitution() throws {
        var (home, away) = clubs()
        let starterID = home.depth(at: .qb)[1].id
        home.move(starterID, to: 0)
        func passers(_ club: GameClub) throws -> Set<Int> {
            var game = try FootballGame(home: club, away: away, seed: 170)
            return Set(game.finish().events.filter { $0.offenseID == club.id }.compactMap(\.passerID))
        }
        XCTAssertEqual(try passers(home), [starterID])
        let index = try XCTUnwrap(home.players.firstIndex { $0.id == starterID })
        home.players[index].weeksOut = 1
        XCTAssertEqual(try passers(home), [home.depth(at: .qb)[1].id])
        home.players[index].weeksOut = 0
        XCTAssertEqual(try passers(home), [starterID])
    }
}
