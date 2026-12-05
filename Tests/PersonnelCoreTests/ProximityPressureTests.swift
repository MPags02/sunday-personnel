import XCTest
@testable import PersonnelCore

final class ProximityPressureTests: XCTestCase {
    /// An interior rusher drives his guard into the pocket before the edge rusher beats the tackle.
    private func drivenBack(proximity: ProximityPressure?) -> PlayEvent {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 300, offenseID: 1, down: 2, toGo: 8, spot: 40, kind: .incompletion, yards: 0)
        play.offensiveUnit = Array(10...20)
        play.defensiveUnit = Array(100...110)
        play.passerID = 10
        play.rusherID = 100
        play.blockerID = 12
        play.extraBlocker = false
        play.coverage = .quarters
        var pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 2.4, pressureTime: 3.4, actionTime: 2.9,
                                separated: false, pressured: false, result: .incomplete, yards: 0)
        pass.rushLane = .edge
        pass.otherRush = RushAssignment(blockerID: 13, rusherID: 101)
        pass.proximity = proximity
        if proximity != nil { pass.additionalPressures = [.init(rusherID: 100, arrival: 2.8)] }
        play.pass = pass
        return play
    }

    func testTheFirstRusherWithinReachLeadsTheChartedPressure() throws {
        let play = drivenBack(proximity: ProximityPressure(time: 2.6, lane: .interior, rusherID: 101))
        let pass = try XCTUnwrap(play.pass)
        XCTAssertFalse(pass.pressured)
        XCTAssertTrue(pass.chartedPressure)
        XCTAssertEqual(play.chartedPressureRusherID, 101)
        XCTAssertEqual(play.chartedPressureDuel?.blockerID, 13)
        XCTAssertEqual(play.additionalPressureParticipants.map(\.rusherID), [100])
        var game = GameRecord(homeID: 1, awayID: 2)
        game.chartsMultiplePressures = true
        game.append(play)
        XCTAssertEqual(game.players[10]?.film?.pressuredDropbacks, 1)
        XCTAssertEqual(game.players[10]?.film?.quarterbackReads?.shortPressures, 1)
        XCTAssertEqual(game.players[101]?.pressures, 1)
        XCTAssertEqual(game.players[101]?.firstPressures, 1)
        XCTAssertEqual(game.players[101]?.film?.rushingReference?.pressures, 1)
        XCTAssertEqual(game.players[100]?.pressures, 1)
        XCTAssertEqual(game.players[100]?.firstPressures, 0)
        XCTAssertEqual(game.players[100]?.film?.rushingReference?.pressures, 0)
        XCTAssertEqual(game.players[13]?.film?.firstPressuresAllowed, 1)
        XCTAssertEqual(game.players[12]?.film?.pressuresAllowed, 1)
        XCTAssertEqual(game.players[12]?.film?.firstPressuresAllowed, 0)
        let film = play.film(name: String.init)
        XCTAssertTrue(film.credits.contains(FilmFact(label: "Pressure", value: "101")))
        XCTAssertTrue(film.chart.contains(FilmFact(label: "Also pressured", value: "100")))
        XCTAssertTrue(film.chart.contains(FilmFact(label: "Rush lane", value: "Interior")))
        XCTAssertTrue(film.chart.contains(FilmFact(label: "Pressure arrival", value: "2.60 s")))
    }

    func testWithinReachAfterTheThrowAndOlderTapeAreNotPressures() throws {
        for proximity in [ProximityPressure(time: 3.0, lane: .interior, rusherID: 101), nil] {
            var play = drivenBack(proximity: proximity)
            play.pass?.additionalPressures = nil
            XCTAssertEqual(play.pass?.chartedPressure, false)
            var game = GameRecord(homeID: 1, awayID: 2)
            game.append(play)
            XCTAssertEqual(game.players[10]?.film?.pressuredDropbacks, 0)
            XCTAssertEqual(game.players[101]?.pressures, 0)
            XCTAssertEqual(game.players[100]?.pressures, 0)
            XCTAssertEqual(game.players[13]?.film?.pressuresAllowed, 0)
        }
        // Older tape decodes without the chart and counts the first rusher to come free.
        var older = try XCTUnwrap(drivenBack(proximity: nil).pass)
        older = PassEvidence(lookedDeep: false, target: nil, routeTime: 2.4, pressureTime: 1.9, actionTime: 2.3,
                             separated: false, pressured: true, result: .sacked, yards: -6)
        let decoded = try JSONDecoder().decode(PassEvidence.self, from: JSONEncoder().encode(older))
        XCTAssertNil(decoded.proximity)
        XCTAssertTrue(decoded.chartedPressure)
        XCTAssertEqual(decoded.chartedPressureTime, 1.9)
    }

    func testAStrongerRushDrivesTheBlockIntoReachSooner() {
        let qb = Career(seed: 64513).clubs[0].depth(at: .qb)[0]
        let rusher = Career(seed: 64513).clubs[1].depth(at: .dt)[0]
        let passer = PocketMovement(setDepth: 7, release: 4, pressure: 9, interiorFirst: false, sawPressure: false,
                                    quarterback: qb, seed: 41)
        func reach(rush: Double, draw: Double = 0.5, free: Double = 9) -> Double? {
            RushProximity.pushed(lane: .interior, width: 1.1, setDepth: 7, rusher: rusher,
                                 pace: RushProximity.pace(protection: 70, rush: rush, draw: draw), free: free, passer: passer)
        }
        let even = try? XCTUnwrap(reach(rush: 70))
        let strong = try? XCTUnwrap(reach(rush: 90))
        XCTAssertNotNil(even)
        XCTAssertLessThan(strong ?? .infinity, even ?? 0)
        XCTAssertLessThan(reach(rush: 70, draw: 1) ?? .infinity, even ?? 0)
        // A rusher who comes free first is charted by that threat instead.
        XCTAssertNil(reach(rush: 70, free: (even ?? 0) - 0.05))
    }

    func testChartsCountAFreeRusherWhoForcedThePlay() throws {
        // #446: a free rusher who forced the sack, scramble, throwaway or a throw under pressure is the charted
        // pressure. Who was first within reach is still filed, but no longer decides it.
        var free = 0, charted = 0, credited = 0, recorded = 0, engagedNearest = 0
        let league = Career(seed: 64519)
        for fixture in league.schedule.prefix(24) {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: 64519 &* 1000 &+ UInt64(fixture.id))
            let record = game.finish()
            for event in record.events {
                guard let pass = event.pass, let forced = pass.forcedPressure, let proximity = pass.proximity else { continue }
                XCTAssertLessThanOrEqual(proximity.time, max(0.65, pass.pressureTime) + 1e-9)
                XCTAssertEqual(pass.chartedPressure, forced)
                if pass.pressured { free += 1 }
                if forced {
                    charted += 1
                    XCTAssertTrue(pass.pressured)
                    XCTAssertTrue(pass.result == .sacked || pass.result == .scrambled || pass.result == .thrownAway
                                  || pass.releasedUnderPressure == true || pass.pressureAction != nil)
                    XCTAssertEqual(event.chartedPressureRusherID, event.rusherID)
                    XCTAssertEqual(pass.chartedPressureTime, pass.pressureTime)
                    if proximity.rusherID != event.rusherID { engagedNearest += 1 }
                    credited += 1 + event.additionalPressureParticipants.count
                    XCTAssertFalse(event.additionalPressureParticipants.contains { $0.rusherID == event.rusherID })
                }
            }
            recorded += record.players.values.reduce(0) { $0 + $1.pressures }
        }
        XCTAssertGreaterThan(free, 200)
        XCTAssertGreaterThan(charted, 0)
        XCTAssertLessThanOrEqual(charted, free)
        // Someone else was nearest on some of them, and it is still the free rusher who is credited.
        XCTAssertGreaterThan(engagedNearest, 0)
        XCTAssertEqual(recorded, credited)
    }
}
