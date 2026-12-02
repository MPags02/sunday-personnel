import Foundation
import XCTest
@testable import PersonnelCore

final class InterceptionReturnFumbleTests: XCTestCase {
    /// Checks one interception whose returner lost the ball and names who recovered it.
    private func reconcile(_ game: GameRecord, at index: Int) throws -> String {
        let play = game.events[index]
        let loose = try XCTUnwrap(play.contactFumble)
        let run = try XCTUnwrap(play.interceptionRun)
        let defender = try XCTUnwrap(play.defenderID)
        // The interceptor carried the ball and the passing team's tackler knocked it out.
        XCTAssertEqual(run.finish, .tackled)
        XCTAssertEqual(loose.carrierID, defender)
        XCTAssertEqual(play.returnerID, defender)
        XCTAssertEqual(loose.forcedBy, run.pursuerID)
        XCTAssertEqual(play.tackle?.playerID, loose.forcedBy)
        XCTAssertTrue(play.offensiveUnit.contains(try XCTUnwrap(loose.forcedBy)))
        // Only the interceptor himself or a member of the passing team is placed near the ball.
        if loose.lost { XCTAssertTrue(play.offensiveUnit.contains(try XCTUnwrap(loose.recoveredBy))) }
        else { XCTAssertEqual(loose.recoveredBy, defender) }
        XCTAssertEqual(play.points, 0)

        // The interception, the return to the fumble and the fumble all stay on the box score.
        let gain = try XCTUnwrap(play.returnYards)
        let before = game.through(index), after = game.through(index + 1)
        func change(_ id: Int, _ value: (PlayerLine) -> Int) -> Int {
            value(after.players[id] ?? PlayerLine()) - value(before.players[id] ?? PlayerLine())
        }
        XCTAssertEqual(change(try XCTUnwrap(play.passerID)) { $0.interceptions }, 1)
        XCTAssertEqual(change(defender) { $0.interceptionsMade ?? 0 }, 1)
        XCTAssertEqual(change(defender) { $0.returnBreakdown?.interceptions.yards ?? 0 }, gain)
        XCTAssertEqual(change(defender) { $0.contactFumbles?.fumbles ?? 0 }, 1)
        XCTAssertEqual(change(defender) { $0.contactFumbles?.lost ?? 0 }, loose.lost ? 1 : 0)
        XCTAssertEqual(change(try XCTUnwrap(loose.forcedBy)) { $0.contactFumbles?.forced ?? 0 }, 1)
        // The interceptor's takeaway is the interception. A passing team recovery is its own takeaway.
        XCTAssertEqual(change(defender) { $0.takeaways }, 1)
        if loose.lost { XCTAssertEqual(change(try XCTUnwrap(loose.recoveredBy)) { $0.takeaways }, 1) }
        // Both clubs turn the ball over when the passing team gets it back.
        let intercepting = play.offenseID == game.homeID ? game.awayID : game.homeID
        XCTAssertEqual(BoxStat.turnovers.contribution(play, for: play.offenseID), 1)
        XCTAssertEqual(BoxStat.turnovers.contribution(play, for: intercepting), loose.lost ? 1 : nil)

        let film = play.film(name: String.init)
        XCTAssertTrue(film.result.contains(loose.lost ? "fumble lost" : "fumble retained"))
        XCTAssertEqual(film.credits.first { $0.label == "Recovered by" }?.value, String(try XCTUnwrap(loose.recoveredBy)))
        XCTAssertNotNil(film.credits.first { $0.label == "Forced fumble" })

        // The recovering club snaps next at the spot of the tackle.
        let own = 100 - play.spot - (try XCTUnwrap(play.pass?.targetAirYards))
        let end = (run.returnFrom ?? own) + gain
        if index + 1 < game.events.count, game.events[index + 1].quarter == play.quarter {
            let next = game.events[index + 1]
            XCTAssertEqual(next.offenseID, loose.lost ? play.offenseID : intercepting)
            XCTAssertEqual([next.spot, next.down], [loose.lost ? 100 - end : end, 1])
        }
        XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play)), play)
        return loose.lost ? "passing team recovered" : "interceptor recovered"
    }

    func testAnInterceptorCanLoseTheBallAtTheTackleAndEitherClubCanHaveItNext() throws {
        var seen = Set<String>(), picks = 0, fumbles = 0
        for seed: UInt64 in [507301, 640239, 168817, 211433, 734121, 905517] where seen.count < 2 {
            var league = Career(seed: seed)
            try league.acceptJob(league.openings[0])
            for fixture in league.schedule where fixture.week <= 18 && seen.count < 2 {
                let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
                let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
                var match = try FootballGame(home: home, away: away, seed: seed &* 5141 &+ UInt64(fixture.id))
                let game = match.finish()
                for index in game.events.indices where game.events[index].kind == .interception {
                    picks += 1
                    guard game.events[index].contactFumble != nil else { continue }
                    fumbles += 1
                    seen.insert(try reconcile(game, at: index))
                }
            }
        }
        XCTAssertEqual(seen, ["passing team recovered", "interceptor recovered"])
        // It stays a rare result.
        XCTAssertLessThan(Double(fumbles) / Double(picks), 0.04)
    }

    func testOnlyTheMadeTackleCanStripTheInterceptorAndBallSecurityMatters() throws {
        let clubs = Career(seed: 168817).clubs
        let offense = Array(clubs[0].players.prefix(11))
        var runner = try XCTUnwrap(clubs[1].players.first { $0.position == .cb })
        var event = PlayEvent(id: 1, quarter: 2, seconds: 400, offenseID: clubs[0].id, down: 2, toGo: 7, spot: 30,
                              kind: .interception, yards: 0)
        event.targetID = offense[7].id
        event.passerID = offense[0].id
        event.pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 1.6, pressureTime: 2.4,
                                  actionTime: 1.7, separated: false, pressured: false, result: .intercepted, yards: 0)
        event.pass?.targetAirYards = 9
        func fumbles(hands: Double) -> Int {
            runner.skills.hands = hands
            var count = 0
            for seed in UInt64(1)...4000 {
                let outcome = InterceptionPursuit.run(runner, offense: offense, event: event, own: 61,
                                                      catchSeed: seed &* 31 &+ 7, chaseSeed: seed &* 17 &+ 3)
                guard let loose = outcome.fumble else { continue }
                count += 1
                XCTAssertEqual(outcome.chart.finish, .tackled)
                XCTAssertEqual(loose.forcedBy, outcome.chart.pursuerID)
                XCTAssertEqual(loose.carrierID, runner.id)
                XCTAssertEqual(loose.lost, loose.recoveredBy != runner.id)
                if loose.lost { XCTAssertTrue(offense.contains { $0.id == loose.recoveredBy }) }
            }
            return count
        }
        let secure = fumbles(hands: 92), loose = fumbles(hands: 40)
        XCTAssertGreaterThan(secure, 0)
        XCTAssertGreaterThan(loose, secure)
    }
}
