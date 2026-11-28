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
        var fairCatches = 0, coverageStops = 0
        for seed in 0..<160 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed), playoff: true)
            let result = game.finish()
            XCTAssertNotEqual(result.homePoints, result.awayPoints)
            let plays = result.events
            let stops = plays.compactMap(\.puntStopID)
            let punts = plays.filter { $0.kind == .punt }
            XCTAssertEqual(punts.count, result.players.values.reduce(0) { $0 + ($1.punting?.punts ?? 0) })
            XCTAssertEqual(punts.reduce(0) { $0 + $1.yards }, result.players.values.reduce(0) { $0 + ($1.punting?.yards ?? 0) })
            XCTAssertEqual(stops.count, result.players.values.reduce(0) { $0 + ($1.puntStops ?? 0) })
            coverageStops += stops.count
            for punt in plays where punt.kind == .punt {
                if let stop = punt.puntStopID {
                    XCTAssertTrue(punt.offensiveUnit.contains(stop))
                    XCTAssertTrue(punt.defensiveUnit.contains(try XCTUnwrap(punt.returnerID)))
                    XCTAssertLessThan(try XCTUnwrap(punt.returnYards), 10)
                }
                if punt.detail.contains("fair catch") {
                    fairCatches += 1
                    XCTAssertNil(punt.returnerID)
                    XCTAssertNil(punt.returnYards)
                }
            }
            if plays.contains(where: { $0.quarter >= 5 }) { gamesInOvertime += 1 }
            XCTAssertEqual(result.homePoints, plays.filter { $0.scoringTeam == home.id }.reduce(0) { $0 + $1.points })
            XCTAssertEqual(result.awayPoints, plays.filter { $0.scoringTeam == away.id }.reduce(0) { $0 + $1.points })
            let passingYards = plays.filter { $0.kind == .completion }.reduce(0) { $0 + $1.yards }
            XCTAssertEqual(passingYards, result.players.values.reduce(0) { $0 + $1.passYards })
            XCTAssertEqual(passingYards, result.players.values.reduce(0) { $0 + $1.receivingYards })
            for club in [home, away] {
                let lines = club.players.compactMap { result.players[$0.id] }
                func total(_ stat: BoxStat) -> Int {
                    plays.compactMap { stat.contribution($0, for: club.id) }.reduce(0, +)
                }
                XCTAssertEqual(total(.points), club.id == home.id ? result.homePoints : result.awayPoints)
                XCTAssertEqual(total(.rushing), lines.reduce(0) { $0 + $1.rushYards })
                XCTAssertEqual(total(.passing), lines.reduce(0) { $0 + $1.passYards })
                XCTAssertEqual(total(.sacks), lines.reduce(0) { $0 + $1.sacksTaken })
                XCTAssertEqual(total(.deep), lines.reduce(0) { $0 + ($1.film?.deepAttempts ?? 0) })
            }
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
                if prior.kind == .kickoff && prior.returnerID == nil { XCTAssertEqual(next.seconds, prior.seconds) }
                else { XCTAssertLessThan(next.seconds, prior.seconds) }
            }
            points += result.homePoints + result.awayPoints
            totalSnaps += plays.count
        }
        print("160 playoff fixtures: \(gamesInOvertime) overtime, \(Double(points) / 320) points/team, \(Double(totalSnaps) / 160) events/game")
        XCTAssertGreaterThan(gamesInOvertime, 0)
        XCTAssertGreaterThan(coverageStops, 0)
        XCTAssertGreaterThan(fairCatches, 0)
        XCTAssertTrue(observed.isSuperset(of: [.punt, .fieldGoal, .missedKick, .interception, .fumble,
                                               .defensivePenalty, .offensivePenalty, .scramble, .kneel, .sack]))
    }

    func testGMDepthOrderAndInjurySubstitution() throws {
        var (home, away) = clubs()
        let starterID = home.depth(at: .qb)[1].id
        home.move(starterID, to: 0)
        func checkStarter(_ expected: Int, for club: GameClub) throws {
            var game = try FootballGame(home: club, away: away, seed: 170)
            var withdrawn = false
            var played = false
            for event in game.finish().events where event.offenseID == club.id {
                if let passer = event.passerID {
                    if withdrawn { XCTAssertNotEqual(passer, expected) }
                    else { XCTAssertEqual(passer, expected); played = true }
                }
                if event.injuredID == expected { withdrawn = true }
            }
            XCTAssertTrue(played || withdrawn)
        }
        try checkStarter(starterID, for: home)
        let index = try XCTUnwrap(home.players.firstIndex { $0.id == starterID })
        home.players[index].weeksOut = 1
        try checkStarter(home.depth(at: .qb)[1].id, for: home)
        home.players[index].weeksOut = 0
        try checkStarter(starterID, for: home)
    }
}
