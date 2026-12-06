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
        // Either club can recover it, or it leaves the field.
        XCTAssertNotNil(loose.travel)
        if let recoverer = loose.recoveredBy {
            XCTAssertTrue((loose.lost ? play.offensiveUnit : play.defensiveUnit).contains(recoverer))
            XCTAssertNil(loose.outOfBounds)
        } else { XCTAssertEqual(loose.outOfBounds, true) }
        if (loose.advance ?? 0) > 0 { XCTAssertTrue(loose.lost, "Only the passing team runs with the ball.") }

        // The interception, the return to the fumble and the fumble all stay on the box score.
        let gain = try XCTUnwrap(play.returnYards)
        let before = game.through(index), after = game.through(index + 1)
        func change(_ id: Int, _ value: (PlayerLine) -> Int) -> Int {
            value(after.players[id] ?? PlayerLine()) - value(before.players[id] ?? PlayerLine())
        }
        XCTAssertEqual(change(try XCTUnwrap(play.passerID)) { $0.interceptions }, 1)
        XCTAssertEqual(change(defender) { $0.interceptionsMade ?? 0 }, 1)
        XCTAssertEqual(change(defender) { $0.returnBreakdown?.interceptions.yards ?? 0 }, gain)
        XCTAssertEqual(change(defender) { $0.returnBreakdown?.interceptions.touchdowns ?? 0 }, 0)
        XCTAssertEqual(change(defender) { $0.contactFumbles?.fumbles ?? 0 }, 1)
        XCTAssertEqual(change(defender) { $0.contactFumbles?.lost ?? 0 }, loose.lost ? 1 : 0)
        XCTAssertEqual(change(try XCTUnwrap(loose.forcedBy)) { $0.contactFumbles?.forced ?? 0 }, 1)
        // The interceptor's takeaway is the interception. A passing team recovery is its own takeaway.
        XCTAssertEqual(change(defender) { $0.takeaways }, 1)
        if loose.lost, let recoverer = loose.recoveredBy { XCTAssertEqual(change(recoverer) { $0.takeaways }, 1) }
        if let recoverer = loose.recoveredBy {
            XCTAssertEqual(change(recoverer) { $0.contactFumbles?.recoveryYards ?? 0 }, loose.advance ?? 0)
            XCTAssertEqual(change(recoverer) { $0.contactFumbles?.recoveryTouchdowns ?? 0 }, play.points >= 6 ? 1 : 0)
        }
        // Both clubs turn the ball over when the passing team gets it back.
        let intercepting = play.offenseID == game.homeID ? game.awayID : game.homeID
        XCTAssertEqual(BoxStat.turnovers.contribution(play, for: play.offenseID), 1)
        XCTAssertEqual(BoxStat.turnovers.contribution(play, for: intercepting), loose.lost ? 1 : nil)

        let film = play.film(name: String.init)
        XCTAssertTrue(film.result.contains(loose.lost ? "fumble lost" : "fumble retained"))
        XCTAssertEqual(film.credits.first { $0.label == "Recovered by" }?.value, loose.recoveredBy.map { String($0) })
        XCTAssertNotNil(film.credits.first { $0.label == "Forced fumble" })
        XCTAssertNotNil(film.credits.first { $0.label == "Target" }, "A fumbled return is no pick six.")

        // The loose-ball rules decide who snaps next and where, from the yard line of the tackle.
        // A pass deflected at the line is intercepted where it came down, not at the target's depth.
        let own = 100 - play.spot - (try XCTUnwrap(play.pass?.interceptionDepth))
        let end = (run.returnFrom ?? own) + gain
        let late = FootballGame.afterTwoMinuteWarning(quarter: play.quarter, playoff: false, seconds: play.seconds)
        let restart = try XCTUnwrap(loose.restart(fumbledAt: end, fourthDownOrLate: late))
        let scoring: Int?
        switch restart {
        case .offenseTouchdown: scoring = intercepting
        case .defenseTouchdown, .safety: scoring = play.offenseID
        default: scoring = nil
        }
        XCTAssertEqual(play.scoringTeam, scoring)
        if restart == .safety {
            XCTAssertEqual(play.points, 2)
        } else if scoring == nil {
            XCTAssertEqual(play.points, 0)
        } else {
            // A touchdown event also carries the result of its conversion.
            switch play.points {
            case 6: break
            case 7: XCTAssertNotNil(play.extraPointKickerID)
            case 8: XCTAssertNotNil(play.scrimmageTry)
            default: XCTFail("Unexpected touchdown total: \(play.points)")
            }
        }
        if index + 1 < game.events.count, game.events[index + 1].quarter == play.quarter, scoring == nil {
            let next = game.events[index + 1]
            switch restart {
            case let .offense(line):
                XCTAssertEqual([next.offenseID, next.spot, next.down], [intercepting, line, 1])
            case let .defense(line):
                XCTAssertEqual([next.offenseID, next.spot, next.down], [play.offenseID, 100 - line, 1])
            case .touchback:
                XCTAssertEqual([next.offenseID, next.spot, next.down], [play.offenseID, 20, 1])
            default: XCTFail("No score expected")
            }
        }
        XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play)), play)
        return loose.lost ? "passing team recovered" : "intercepting club kept it"
    }

    func testAnInterceptorCanLoseTheBallAtTheTackleAndEitherClubCanHaveItNext() throws {
        var seen = Set<String>(), picks = 0, fumbles = 0
        for seed: UInt64 in [507301, 640239, 168817, 211433, 734121, 905517,
                                    312007, 488213, 579931, 663457, 771029, 846613] where seen.count < 2 || picks < 800 {
            var league = Career(seed: seed)
            try league.acceptJob(league.openings[0])
            for fixture in league.schedule where fixture.week <= 18 && (seen.count < 2 || picks < 800) {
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
        XCTAssertEqual(seen, ["passing team recovered", "intercepting club kept it"])
        // It stays a rare result, judged on at least 800 interceptions rather than wherever both outcomes first appear.
        XCTAssertGreaterThanOrEqual(picks, 800)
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
                // With no teammates placed, only he or the passing team can recover it.
                if let recoverer = loose.recoveredBy {
                    XCTAssertEqual(loose.lost, recoverer != runner.id)
                    if loose.lost { XCTAssertTrue(offense.contains { $0.id == recoverer }) }
                }
            }
            return count
        }
        let secure = fumbles(hands: 92), loose = fumbles(hands: 40)
        XCTAssertGreaterThan(secure, 0)
        XCTAssertGreaterThan(loose, secure)
    }

    func testTheInterceptorsTeammatesTheyPassPlacedCanReachHisLooseBall() throws {
        let clubs = Career(seed: 64513).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]),
                              nickel: false, heavy: false, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        let runner = group.defense[7]
        var event = PlayEvent(id: 1, quarter: 2, seconds: 400, offenseID: clubs[0].id, down: 2, toGo: 7, spot: 30,
                              kind: .interception, yards: 0)
        event.targetID = group.offense[7].id
        event.passerID = group.passer.id
        event.pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 1.6, pressureTime: 2.4,
                                  actionTime: 1.7, separated: false, pressured: false, result: .intercepted, yards: 0)
        event.pass?.targetAirYards = 9
        // A zone defender near the catch, a safety too deep to matter, and the front at the line.
        let near = ReceptionPursuer(defender: group.defense[5], width: -6, depth: 7)
        let far = ReceptionPursuer(defender: group.defense[9], width: 20, depth: 150)
        let coverage = CatchRun(catchPoint: FieldPoint(depth: 9, width: -8), flight: 0.5, afterCatch: 0, yardsAfterCatch: 0,
                                pursuers: [near, far], pocketDepth: 7)
        let placed = InterceptionPursuit.Teammates(front: Array(group.defense.prefix(4)), coverage: coverage)
        let teammates = Set(group.defense.prefix(4).map(\.id) + [near.defender.id])
        var fumbles = 0, lostAlone = 0, lostPlaced = 0, byTeammates = 0, moved = 0
        for seed in UInt64(1)...6000 {
            let catchSeed = seed &* 31 &+ 7, chaseSeed = seed &* 17 &+ 3
            let aloneRun = InterceptionPursuit.run(runner, offense: group.offense, event: event, own: 61,
                                                   catchSeed: catchSeed, chaseSeed: chaseSeed)
            let helpedRun = InterceptionPursuit.run(runner, offense: group.offense, event: event, own: 61,
                                                    catchSeed: catchSeed, chaseSeed: chaseSeed, teammates: placed)
            // A teammate's block can change who reaches the runner. On a return nobody blocked, who can recover
            // never decides whether he fumbled or who forced it.
            guard helpedRun.chart.blocks == nil else { continue }
            let alone = aloneRun.fumble, helped = helpedRun.fumble
            XCTAssertEqual(alone?.forcedBy, helped?.forcedBy)
            guard let alone, let helped else { continue }
            fumbles += 1
            lostAlone += alone.lost ? 1 : 0
            lostPlaced += helped.lost ? 1 : 0
            if let recoverer = helped.recoveredBy, recoverer != runner.id, !helped.lost {
                XCTAssertTrue(teammates.contains(recoverer))
                byTeammates += 1
            }
            XCTAssertNotEqual(helped.recoveredBy, far.defender.id)
            if let recoverer = alone.recoveredBy, !alone.lost { XCTAssertEqual(recoverer, runner.id) }
            // The same ball, so a placed teammate can only take a recovery from someone else.
            if helped.recoveredBy != alone.recoveredBy { XCTAssertTrue(teammates.contains(try XCTUnwrap(helped.recoveredBy))) }
            if helped.travel != 0 { moved += 1 }
        }
        XCTAssertGreaterThan(fumbles, 20)
        XCTAssertGreaterThan(byTeammates, 0)
        XCTAssertLessThan(lostPlaced, lostAlone)
        XCTAssertGreaterThan(moved, 0, "The loose ball moves as on any fumble.")
    }

    /// The teammates the pass placed get into chasers' paths and hold them, so the return runs farther. Without
    /// them nobody blocks and the return is the one the chasers alone allow.
    func testTheInterceptorsTeammatesBlockForHisReturn() throws {
        let clubs = Career(seed: 64513).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[0]), defenders: try AvailableRoster(clubs[1]),
                              nickel: false, heavy: false, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        let runner = group.defense[7]
        var event = PlayEvent(id: 1, quarter: 2, seconds: 400, offenseID: clubs[0].id, down: 2, toGo: 7, spot: 30,
                              kind: .interception, yards: 0)
        event.targetID = group.offense[7].id
        event.passerID = group.passer.id
        event.pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 1.6, pressureTime: 2.4,
                                  actionTime: 1.7, separated: false, pressured: false, result: .intercepted, yards: 0)
        event.pass?.targetAirYards = 9
        // Underneath zones between the catch and the passer, and the front at the line.
        let zones = [ReceptionPursuer(defender: group.defense[5], width: -4, depth: 5),
                     ReceptionPursuer(defender: group.defense[6], width: 3, depth: 4)]
        let coverage = CatchRun(catchPoint: FieldPoint(depth: 9, width: -8), flight: 0.5, afterCatch: 0, yardsAfterCatch: 0,
                                pursuers: zones, pocketDepth: 7)
        let placed = InterceptionPursuit.Teammates(front: Array(group.defense.prefix(4)), coverage: coverage)
        let teammates = Set(group.defense.prefix(4).map(\.id) + zones.map(\.defender.id))
        let passing = Set(group.offense.map(\.id))
        var aloneYards = 0, helpedYards = 0, blocked = 0, blockedReturns = 0, gainedOnBlocks = 0
        for seed in UInt64(1)...2000 {
            let catchSeed = seed &* 31 &+ 7, chaseSeed = seed &* 17 &+ 3
            let alone = InterceptionPursuit.run(runner, offense: group.offense, event: event, own: 61,
                                                catchSeed: catchSeed, chaseSeed: chaseSeed)
            let helped = InterceptionPursuit.run(runner, offense: group.offense, event: event, own: 61,
                                                 catchSeed: catchSeed, chaseSeed: chaseSeed, teammates: placed)
            XCTAssertNil(alone.chart.blocks, "With no teammates placed nobody blocks.")
            aloneYards += alone.yards
            helpedYards += helped.yards
            for block in helped.chart.blocks ?? [] {
                XCTAssertTrue(teammates.contains(block.blockerID))
                XCTAssertTrue(passing.contains(block.chaserID))
                blocked += 1
            }
            // A held chaser can still make the tackle once he is free, but the play is unchanged without a block.
            if helped.chart.blocks == nil { XCTAssertEqual(helped.yards, alone.yards) }
            else { blockedReturns += 1; gainedOnBlocks += helped.yards - alone.yards }
        }
        XCTAssertGreaterThan(blocked, 100)
        XCTAssertGreaterThan(helpedYards, aloneYards)
        // A rusher is facing the passer at the pick. He recognizes it, stops his rush and turns before he can
        // reach even the line he rushed from. The coverage moves as it does toward a completed catch.
        let escorts = placed.escorts(excluding: runner.id, air: 9)
        for rusher in group.defense.prefix(4) {
            let escort = try XCTUnwrap(escorts.first { $0.athlete.id == rusher.id })
            let turned = ReceptionPursuer.reaction(rusher) + RushApproach.stopTime(rusher)
            XCTAssertEqual(escort.arrival(9, 0), turned, accuracy: 1e-9)
            XCTAssertGreaterThan(escort.arrival(9, 6), turned)
        }
        for zone in zones {
            let escort = try XCTUnwrap(escorts.first { $0.athlete.id == zone.defender.id })
            XCTAssertEqual(escort.arrival(2, 1), LooseBall.arrival(.pursuit(zone, elapsed: 0.5), of: zone.defender,
                                                                   at: FieldPoint(depth: 7, width: 1)), accuracy: 1e-9)
        }
        // A held chaser loses seconds, not a step: a block buys several yards on average.
        XCTAssertGreaterThan(Double(gainedOnBlocks) / Double(max(1, blockedReturns)), 3, "\(gainedOnBlocks) over \(blockedReturns)")
    }

    /// A sealed chaser is held where the block met him on his path, for at least the shortest perimeter hold,
    /// and a teammate already engaged takes on nobody else.
    func testABlockHoldsTheChaserWhereItMetHim() throws {
        let clubs = Career(seed: 64513).clubs
        let chaser = clubs[0].depth(at: .og)[0], blocker = clubs[1].depth(at: .lb)[0], other = clubs[1].depth(at: .s)[0]
        let start = InterceptionPursuit.Chaser(athlete: chaser, forward: 20, across: 0, reaction: 0.4, topSpeed: 7,
                                               acceleration: 4.5, wrap: 0.5)
        // The blocker can be anywhere on the chaser's path from 0.9 seconds after the pick.
        let escorts: [(athlete: Athlete, arrival: (Double, Double) -> Double)] = [(blocker, { _, _ in 0.9 }), (other, { _, _ in 0.9 })]
        var sealed = 0
        for seed in UInt64(1)...400 {
            var engaged = Set<Int>()
            guard let block = InterceptionPursuit.engage(start, toward: 0, 0, by: 3, escorts: escorts, engaged: &engaged, seed: seed) else {
                XCTAssertEqual(engaged, [blocker.id], "He slipped the first teammate to reach him.")
                continue
            }
            sealed += 1
            XCTAssertEqual(block.blocker.id, blocker.id)
            XCTAssertEqual(engaged, [blocker.id])
            XCTAssertGreaterThanOrEqual(block.held.reaction, 0.9 + 1.15 - 1e-9)
            XCTAssertLessThan(block.held.forward, 20)
            XCTAssertGreaterThan(block.held.forward, 0)
            XCTAssertEqual(block.held.across, 0, accuracy: 1e-9)
            // Nobody blocks a chaser who reaches the runner first.
            var none = Set<Int>()
            XCTAssertNil(InterceptionPursuit.engage(start, toward: 0, 0, by: 0.8, escorts: escorts, engaged: &none, seed: seed))
            XCTAssertEqual(none, [])
        }
        XCTAssertGreaterThan(sealed, 100)
        XCTAssertLessThan(sealed, 400, "Some chasers slip the block.")
    }

    func testAScoreAfterTheInterceptorFumblesBelongsToTheRecoverer() throws {
        var event = PlayEvent(id: 0, quarter: 2, seconds: 400, offenseID: 8, down: 2, toGo: 7, spot: 41, kind: .interception, yards: 0)
        event.passerID = 10
        event.targetID = 85
        event.defenderID = 24
        event.pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 1.6, pressureTime: 2.4,
                                  actionTime: 1.7, separated: false, pressured: false, result: .intercepted, yards: 0)
        event.returnerID = 24
        event.returnYards = 18
        event.offensiveUnit = [10, 85, 70]
        event.defensiveUnit = [24, 91]
        event.interceptionRun = InterceptionRun(fieldedAt: 40, finish: .tackled, pursuerID: 70, returnTenths: 30)
        event.contactFumble = ContactFumble(carrierID: 24, forcedBy: 70, recoveredBy: 85, lost: true, travel: -1, advance: 57)
        event.points = 6
        event.scoringTeam = 8
        event.finishTackleChart()
        var game = GameRecord(homeID: 8, awayID: 3)
        game.append(event)
        XCTAssertEqual(game.players[24]?.returnBreakdown?.interceptions.yards, 18)
        XCTAssertEqual(game.players[24]?.returnBreakdown?.interceptions.touchdowns, 0)
        XCTAssertNil(game.players[24]?.returnTD)
        XCTAssertEqual(game.players[85]?.contactFumbles, ContactFumbleLine(opponentRecoveries: 1, recoveryYards: 57, recoveryTouchdowns: 1))
        XCTAssertEqual(game.players[70]?.recordedTackles?.solo, 1)
        let score = ScoringPlay(event, club: 8, awayScore: 0, homeScore: 6)
        XCTAssertEqual(score.action, .recovery)
        XCTAssertEqual(score.scorer, 85)
        XCTAssertEqual(event.film(name: String.init).credits.first { $0.label == "Target" }?.value, "85", "A fumbled return is no pick six.")
    }
}
