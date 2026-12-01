import Foundation
import XCTest
@testable import PersonnelCore

final class EndZoneInterceptionTests: XCTestCase {
    func testClockDistanceAndVisibleTrafficChangeTheDecisionBeforeTheReturn() throws {
        let league = Career(seed: 168817)
        let cb = try XCTUnwrap(league.clubs[0].players.first { $0.position == .cb })
        let ordinary = InterceptionSituation(quarter: 2, seconds: 468, defensiveLead: 0, opponentsTimeouts: 2)
        let protectedLead = InterceptionSituation(quarter: 4, seconds: 18, defensiveLead: 3, opponentsTimeouts: 1)
        let lastChance = InterceptionSituation(quarter: 4, seconds: 3, defensiveLead: -3, opponentsTimeouts: 2)
        XCTAssertFalse(protectedLead.bringItOut(cb, from: 0, closest: 8, laneThreats: 0, towardsField: 4, decision: 1))
        XCTAssertFalse(ordinary.bringItOut(cb, from: -8, closest: 0.4, laneThreats: 2, towardsField: 0, decision: 0.5))
        XCTAssertTrue(ordinary.bringItOut(cb, from: 0, closest: 5, laneThreats: 0, towardsField: 3, decision: 0.5))
        XCTAssertFalse(ordinary.bringItOut(cb, from: -4, closest: 3, laneThreats: 2, towardsField: 1, decision: 0.4))
        XCTAssertTrue(lastChance.bringItOut(cb, from: -4, closest: 3, laneThreats: 2, towardsField: 1, decision: 0.4))
    }

    func testScreenInterceptedInTheFieldDoesNotFileAnUnusedEscort() throws {
        let seed: UInt64 = 516079
        var league = Career(seed: seed)
        try league.acceptJob(league.openings[0])
        let fixture = try XCTUnwrap(league.schedule.first { $0.id == 206 })
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
        let play = try XCTUnwrap(game.finish().events.first { $0.id == 126 })
        XCTAssertEqual(play.kind, .interception)
        XCTAssertEqual(play.spot, 95)
        XCTAssertEqual(play.pass?.targetAirYards, 1)
        XCTAssertEqual(play.returnYards, 3)
        XCTAssertNil(play.interceptionRun)
        XCTAssertNil(play.pass?.interceptedScreenEscort)
    }

    func testSignedFixturesKeepTheAwardTheLiveRunAndOriginalGoalDistinct() throws {
        let seed: UInt64 = 99113
        var league = Career(seed: seed)
        try league.acceptJob(league.openings[0])
        var knee = 0, ran = 0, fromField = 0
        var filedMomentum = false
        for f in league.schedule where f.week <= 18 {
            let home = league.weeklyPlan(for: f.home, against: f.away).team
            let away = league.weeklyPlan(for: f.away, against: f.home).team
            var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(f.id))
            let book = game.finish()
            for (i, p) in book.events.enumerated() where p.kind == .interception {
                let origin = min(100, max(-9,100 - p.spot - (try XCTUnwrap(p.pass?.targetAirYards))))
                guard let chart = p.interceptionRun else {
                    XCTAssertGreaterThan(origin, 0)
                    continue
                }
                XCTAssertEqual(chart.fieldedAt, origin)
                guard origin <= 0 || chart.returnFrom != nil else { continue }
                let spot: Int
                if chart.finish == .touchback || chart.finish == .momentum {
                    XCTAssertNil(p.returnerID)
                    XCTAssertNil(p.returnYards)
                    XCTAssertEqual(p.points, 0)
                    if chart.finish == .momentum {
                        fromField += 1
                        XCTAssertGreaterThan(origin, 0)
                        XCTAssertLessThanOrEqual(try XCTUnwrap(chart.returnFrom), 0)
                        if f.id == 183 && p.id == 143 {
                            let interceptor = try XCTUnwrap((home.players + away.players).first { $0.id == p.defenderID })
                            XCTAssertEqual(interceptor.name, "Quentin Soto")
                            XCTAssertEqual(origin, 1)
                            XCTAssertEqual(chart.returnFrom, -3)
                            filedMomentum = true
                        }
                        spot = origin
                    } else {
                        knee += 1
                        XCTAssertLessThanOrEqual(origin, 0)
                        spot = 20
                    }
                } else {
                    ran += 1
                    XCTAssertTrue(chart.attemptedFromEndZone == true)
                    XCTAssertEqual(p.defenderID, p.returnerID)
                    spot = (chart.returnFrom ?? origin) + (try XCTUnwrap(p.returnYards))
                    if chart.finish == .touchdown { XCTAssertEqual(spot, 100); XCTAssertGreaterThanOrEqual(p.points, 6) }
                    else { XCTAssertTrue((1...99).contains(spot)) }
                }
                let film = p.film(name: { String($0) })
                if chart.finish == .momentum || chart.finish == .touchback {
                    XCTAssertEqual(film.credits.first { $0.label == "Ball awarded" }?.value, "Own \(spot)")
                } else {
                    let start = try XCTUnwrap(film.chart.first { $0.label == "Intercepted at" }?.value)
                    let end = chart.finish == .touchdown ? "Touchdown" : spot == 50 ? "Midfield" : spot < 50 ? "Own \(spot)" : "Opponent \(100 - spot)"
                    XCTAssertEqual(film.credits.first { $0.label == "Return" }?.value, "\(start) → \(end)")
                }
                if chart.finish != .touchdown, i + 1 < book.events.count, book.events[i+1].quarter == p.quarter {
                    XCTAssertEqual(book.events[i+1].spot, spot)
                    XCTAssertNotEqual(book.events[i+1].offenseID, p.offenseID)
                    XCTAssertEqual(book.events[i+1].down, 1)
                }
                XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(p)),p)
            }
        }
        XCTAssertGreaterThan(knee,0)
        XCTAssertGreaterThan(ran,0)
        XCTAssertGreaterThan(fromField,0)
        XCTAssertTrue(filedMomentum)
    }
}
