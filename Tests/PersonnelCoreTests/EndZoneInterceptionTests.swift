import Foundation
import XCTest
@testable import PersonnelCore

final class EndZoneInterceptionTests: XCTestCase {
    func testClockDistanceAndTrafficChangeTheDecision() throws {
        let cb = try XCTUnwrap(Career(seed: 168817).clubs[0].players.first { $0.position == .cb })
        func situation(_ quarter: Int, _ seconds: Int, lead: Int, timeouts: Int) -> InterceptionSituation {
            InterceptionSituation(quarter: quarter, seconds: seconds, defensiveLead: lead, opponentsTimeouts: timeouts)
        }
        let ordinary = situation(2, 468, lead: 0, timeouts: 2)
        XCTAssertFalse(ordinary.bringItOut(cb, from: -8, closest: 0.4, laneThreats: 2, towardsField: 0, decision: 0.5))
        XCTAssertTrue(ordinary.bringItOut(cb, from: 0, closest: 5, laneThreats: 0, towardsField: 3, decision: 0.5))
        // A team that can kneel out the game, or that wins on this interception in overtime, never risks a return.
        for finished in [situation(4, 18, lead: 3, timeouts: 1), situation(5, 300, lead: 3, timeouts: 2)] {
            XCTAssertFalse(finished.bringItOut(cb, from: 0, closest: 8, laneThreats: 0, towardsField: 4, decision: 1))
        }
        // With no snap left, a trailing team takes the same return it would normally decline.
        let lastChance = situation(4, 3, lead: -3, timeouts: 2)
        XCTAssertFalse(ordinary.bringItOut(cb, from: -4, closest: 3, laneThreats: 2, towardsField: 1, decision: 0.4))
        XCTAssertTrue(lastChance.bringItOut(cb, from: -4, closest: 3, laneThreats: 2, towardsField: 1, decision: 0.4))
    }

    /// Reconciles one goal-line interception and names its results. Returns nothing for an ordinary field return.
    private func reconcile(_ game: GameRecord, at index: Int) throws -> Set<String> {
        let play = game.events[index]
        let own = max(-9, 100 - play.spot - (try XCTUnwrap(play.pass?.interceptionDepth)))
        // A field return also carries a chart. Only an end-zone catch or catching momentum gives it a decision.
        guard let run = play.interceptionRun, own <= 0 || run.returnFrom != nil else {
            XCTAssertGreaterThan(own, 0, "An end-zone interception needs a recorded decision.")
            return []
        }
        let start = try XCTUnwrap(run.returnFrom)
        XCTAssertEqual(run.fieldedAt, own)
        XCTAssertLessThanOrEqual(start, 0)
        let defender = try XCTUnwrap(play.defenderID)
        let film = play.film(name: { String($0) })
        var results = Set<String>()
        let spot: Int
        switch run.finish {
        case .touchback, .momentum:
            XCTAssertNil(play.returnerID)
            XCTAssertNil(play.returnYards)
            XCTAssertEqual(play.points, 0)
            XCTAssertEqual(run.finish == .momentum, own > 0)
            spot = own > 0 ? own : 20
            results.insert(own > 0 ? "momentum" : "touchback")
            if run.pursuerID != nil { results.insert("stopped inside") }
            XCTAssertEqual(film.credits.first { $0.label == "Ball awarded" }?.value, "Own \(spot)")
        case .tackled, .sideline, .touchdown:
            results.insert("returned")
            XCTAssertEqual(play.returnerID, defender)
            spot = start + (try XCTUnwrap(play.returnYards))
            XCTAssertEqual(run.finish == .touchdown, spot == 100)
            XCTAssertEqual(play.points >= 6, run.finish == .touchdown)
            XCTAssertTrue((1...100).contains(spot))
            XCTAssertNotNil(film.credits.first { $0.label == "Return" })
        }
        // The tackle belongs to a member of the passing team, never the interceptor's club.
        XCTAssertEqual(play.tackle?.playerID, run.pursuerID)
        if let tackler = run.pursuerID { XCTAssertTrue(play.offensiveUnit.contains(tackler)) }
        // Replaying just this play charges its interception, return and tackle once.
        let before = game.through(index), after = game.through(index + 1)
        func change(_ id: Int, _ value: (PlayerLine) -> Int) -> Int {
            value(after.players[id] ?? PlayerLine()) - value(before.players[id] ?? PlayerLine())
        }
        XCTAssertEqual(change(defender) { $0.interceptionsMade ?? 0 }, 1)
        XCTAssertEqual(change(defender) { $0.takeaways }, 1)
        XCTAssertEqual(change(defender) { $0.returnBreakdown?.interceptions.attempts ?? 0 }, play.returnerID == nil ? 0 : 1)
        XCTAssertEqual(change(defender) { $0.returnYards ?? 0 }, play.returnYards ?? 0)
        XCTAssertEqual(change(try XCTUnwrap(play.passerID)) { $0.interceptions }, 1)
        if let tackler = run.pursuerID { XCTAssertEqual(change(tackler) { $0.recordedTackles?.solo ?? 0 }, 1) }
        // The next snap starts at the recorded spot unless a score or a new half intervenes.
        if play.points == 0, index + 1 < game.events.count {
            let next = game.events[index + 1]
            // A returner who fumbles and keeps the ball restarts where it was recovered; one who loses it does not
            // keep the ball at all.
            if play.contactFumble?.lost != true,
               next.quarter == play.quarter || (next.kind != .kickoff && [2, 4].contains(next.quarter)) {
                XCTAssertNotEqual(next.offenseID, play.offenseID)
                XCTAssertEqual([next.spot, next.down], [spot + (play.contactFumble?.travel ?? 0), 1])
            }
        }
        XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play)), play)
        return results
    }

    func testEveryGoalLineInterceptionReconcilesToTheNextSnapBoxScoreAndFilm() throws {
        var seen = Set<String>()
        // A season can pass without an end-zone touchback, so later seasons widen the sample until both finishes appear.
        for seed: UInt64 in [99113, 99114, 99115, 99116] where !seen.isSuperset(of: ["touchback", "returned"]) {
            var league = Career(seed: seed)
            try league.acceptJob(league.openings[0])
            for fixture in league.schedule where fixture.week <= 18 {
                let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
                let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
                var match = try FootballGame(home: home, away: away, seed: seed &* 5141 &+ UInt64(fixture.id))
                let game = match.finish()
                for index in game.events.indices where game.events[index].kind == .interception {
                    seen.formUnion(try reconcile(game, at: index))
                }
            }
        }
        // One season can have no momentum award or stop in the end zone. The next test finds those.
        XCTAssertTrue(seen.isSuperset(of: ["touchback", "returned"]), "\(seen)")
    }

    func testMomentumAwardsAndStopsInTheEndZoneReconcileOnGoalLineDrives() throws {
        let clubs = Career(seed: 99113).clubs
        let wanted: Set<String> = ["momentum", "stopped inside"]
        var seen = Set<String>()
        // Each result appears about two to six times in 10,000 of these drives.
        for seed in 1...40_000 {
            let home = clubs[seed % 32]
            var match = try FootballGame(home: home, away: clubs[(seed + 1) % 32], seed: UInt64(seed),
                                         regulationQuarter: 2, seconds: 700, homeDriveAt: 70, homeTimeouts: 3)
            for _ in 0..<8 {
                guard let play = match.advance(), play.offenseID == home.id else { break }
                guard play.interceptionRun != nil else { continue }
                _ = match.advance()
                seen.formUnion(try reconcile(match.record, at: play.id))
                break
            }
            if seen.isSuperset(of: wanted) { break }
        }
        XCTAssertEqual(wanted.subtracting(seen), [])
    }

    func testAnOlderEndZoneInterceptionStaysUncharted() throws {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 256, offenseID: 1, down: 1, toGo: 10, spot: 85,
                             kind: .interception, yards: 0)
        play.offensiveUnit = [3]
        play.defensiveUnit = [8]
        play.defenderID = 8
        let saved = try JSONEncoder().encode(play)
        XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("interceptionRun"))
        var old = try JSONDecoder().decode(PlayEvent.self, from: saved)
        old.finishTackleChart()
        XCTAssertNil(old.interceptionRun)
        XCTAssertNil(old.tackle)
        XCTAssertFalse(old.tackleEligible)
        XCTAssertFalse(old.film(name: { String($0) }).chart.contains { $0.label == "Intercepted at" })
    }
}
