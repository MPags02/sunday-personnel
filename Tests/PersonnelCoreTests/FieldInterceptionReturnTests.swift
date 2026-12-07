import Foundation
import XCTest
@testable import PersonnelCore

final class FieldInterceptionReturnTests: XCTestCase {
    private struct Season {
        let league: Career
        let seed: UInt64

        init(_ seed: UInt64) throws {
            var league = Career(seed: seed)
            try league.acceptJob(league.openings[0])
            self.league = league
            self.seed = seed
        }

        func games(_ body: (GameRecord, [Int: Athlete]) throws -> Bool) throws {
            for fixture in league.schedule where fixture.week <= 18 {
                let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
                let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
                let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
                var match = try FootballGame(home: home, away: away, seed: seed &* 5141 &+ UInt64(fixture.id))
                if try !body(match.finish(), roster) { return }
            }
        }
    }

    /// Checks one interception secured between the goal lines and names what happened on it.
    private func reconcile(_ game: GameRecord, at index: Int, roster: [Int: Athlete]) throws -> Set<String> {
        let play = game.events[index]
        let own = 100 - play.spot - (try XCTUnwrap(play.pass?.interceptionDepth))
        guard (1...99).contains(own) else { return [] }
        let run = try XCTUnwrap(play.interceptionRun, "A field return is charted from the catch.")
        XCTAssertEqual(run.fieldedAt, own)
        // Catching momentum into the end zone belongs to the end-zone checks.
        guard run.returnFrom == nil else { return [] }
        XCTAssertNil(run.attemptedFromEndZone)
        let defender = try XCTUnwrap(play.defenderID)
        let pass = try XCTUnwrap(play.pass)
        var seen = Set<String>()
        if let start = pass.interceptionStart {
            // Only the receiver's own marker has a charted start, and he is the interceptor.
            XCTAssertEqual(start.defenderID, defender)
            XCTAssertEqual(start.defenderID, play.targetDefender)
            seen.insert(start.undercut ? "undercut" : start.receiverForward > 0.3 ? "receiver in front" : "receiver beside or past")
        }
        XCTAssertEqual(play.returnerID, defender)
        let gain = try XCTUnwrap(play.returnYards)
        let end = own + gain
        XCTAssertTrue((1...100).contains(end))
        let score = play.points >= 6 && play.scoringTeam != play.offenseID
        XCTAssertEqual(run.finish == .touchdown, end == 100)
        XCTAssertEqual(run.finish == .touchdown, score)
        XCTAssertEqual(run.finish == .sideline, play.ranOutOfBounds == true)
        // Only a member of the passing team who reached the runner ends the return.
        XCTAssertEqual(play.tackle?.playerID, run.pursuerID)
        if run.recoveredToTackle == true {
            let tackler = try XCTUnwrap(run.pursuerID)
            XCTAssertTrue(play.film(name: String.init).chart.contains(FilmFact(label: "Recovered to tackle", value: String(tackler))))
        }
        XCTAssertEqual(run.pursuerID != nil, run.finish == .tackled)
        XCTAssertNil(play.tackle?.assistID)
        if let stop = run.pursuerID {
            XCTAssertTrue(play.offensiveUnit.contains(stop))
            XCTAssertNotEqual(stop, defender)
            if stop == play.targetID { seen.insert("target stop") }
            if let position = roster[stop]?.position, [.ot, .og, .c].contains(position) { seen.insert("lineman stop") }
            if stop == play.passerID { seen.insert("passer stop") }
        }
        for block in run.blocks ?? [] {
            // Only a teammate of the interceptor blocks, and only a member of the passing team is blocked.
            XCTAssertTrue(play.defensiveUnit.contains(block.blockerID))
            XCTAssertNotEqual(block.blockerID, defender)
            XCTAssertTrue(play.offensiveUnit.contains(block.chaserID))
            seen.insert("blocked")
        }
        XCTAssertEqual(Set((run.blocks ?? []).map(\.blockerID)).count, run.blocks?.count ?? 0, "Each teammate takes on one chaser.")
        XCTAssertEqual(Set((run.blocks ?? []).map(\.chaserID)).count, run.blocks?.count ?? 0)
        if score { seen.insert("touchdown") }
        else if gain < 0 { seen.insert("loss") }
        else if gain == 0 { seen.insert("zero") }
        else if (14...19).contains(gain) { seen.insert("14-19") }
        if run.finish == .sideline { seen.insert("sideline") }

        // This play alone adds the interception, the return and the stop to the box score.
        let before = game.through(index), after = game.through(index + 1)
        func change(_ id: Int, _ value: (PlayerLine) -> Int) -> Int {
            value(after.players[id] ?? PlayerLine()) - value(before.players[id] ?? PlayerLine())
        }
        XCTAssertEqual(change(defender) { $0.interceptionsMade ?? 0 }, 1)
        XCTAssertEqual(change(defender) { $0.returnBreakdown?.interceptions.attempts ?? 0 }, 1)
        XCTAssertEqual(change(defender) { $0.returnBreakdown?.interceptions.yards ?? 0 }, gain)
        XCTAssertEqual(change(defender) { $0.returnBreakdown?.interceptions.touchdowns ?? 0 }, score ? 1 : 0)
        XCTAssertEqual(change(defender) { $0.returnYards ?? 0 }, gain)
        XCTAssertEqual(change(try XCTUnwrap(play.passerID)) { $0.interceptions }, 1)
        if let stop = run.pursuerID { XCTAssertEqual(change(stop) { $0.recordedTackles?.solo ?? 0 }, 1) }

        // The film names the catch spot, where the return ended and the tackler.
        let film = play.film(name: { roster[$0]?.name ?? "Unknown" })
        XCTAssertNotNil(film.chart.first { $0.label == "Intercepted at" })
        XCTAssertNotNil(film.credits.first { $0.label == "Return" })
        // The intercepting club snaps next from the end of the return, unless the returner lost the ball. A fumble his
        // team recovers moves the ball by its travel and the recoverer's advance, both toward the goal his team attacks.
        // After the two-minute warning a teammate's recovery ahead of the fumble comes back to it (NFL Rule 8-7-6).
        if !score, play.contactFumble?.lost != true, index + 1 < game.events.count, game.events[index + 1].quarter == play.quarter {
            let next = game.events[index + 1]
            let late = FootballGame.afterTwoMinuteWarning(quarter: play.quarter, playoff: false, seconds: play.seconds)
            let loose = play.contactFumble.map { fumble in
                late && fumble.recoveredBy != fumble.carrierID ? min(0, fumble.travel ?? 0) : (fumble.travel ?? 0) + (fumble.advance ?? 0)
            } ?? 0
            XCTAssertNotEqual(next.offenseID, play.offenseID)
            XCTAssertEqual([next.spot, next.down], [end + loose, 1])
        }
        XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play)), play)
        return seen
    }

    func testFieldReturnsStartAtTheCatchAndEndWithAnActualPursuerTheSidelineOrAScore() throws {
        let wanted: Set<String> = ["touchdown", "loss", "zero", "14-19", "sideline", "target stop", "lineman stop", "passer stop",
                                   "undercut", "receiver in front", "receiver beside or past", "blocked"]
        var seen = Set<String>(), checked = 0
        // Each result appears in one opening season. A loss is the rarest, so a second season may be needed.
        for seed: UInt64 in [507301, 640239, 42607] where !seen.isSuperset(of: wanted) {
            try Season(seed).games { game, roster in
                for index in game.events.indices where game.events[index].kind == .interception {
                    seen.formUnion(try reconcile(game, at: index, roster: roster))
                    checked += 1
                }
                return !seen.isSuperset(of: wanted) || checked < 300
            }
        }
        XCTAssertEqual(wanted.subtracting(seen), [])
    }

    /// Actual field interceptions by the receiver's marker, with the athletes on the field.
    private func markerPicks(_ count: Int) throws -> [(PlayEvent, Athlete, [Athlete], InterceptionStart)] {
        var samples = [(PlayEvent, Athlete, [Athlete], InterceptionStart)]()
        try Season(507301).games { game, roster in
            for play in game.events where play.kind == .interception {
                guard let air = play.pass?.interceptionDepth, (20...80).contains(100 - play.spot - air),
                      let start = play.pass?.interceptionStart,
                      let interceptor = play.defenderID.flatMap({ roster[$0] }) else { continue }
                let offense = play.offensiveUnit.compactMap { roster[$0] }
                guard offense.count == 11 else { continue }
                samples.append((play, interceptor, offense, start))
            }
            return samples.count < count
        }
        XCTAssertGreaterThanOrEqual(samples.count, count)
        return Array(samples.prefix(count))
    }

    func testTheReceiversSpotAndStrideAtThePickDecideTheReturn() throws {
        let samples = try markerPicks(80)
        func replay(_ chart: (InterceptionStart) -> InterceptionStart) -> (yards: Int, scores: Int, targetStops: Int) {
            var yards = 0, scores = 0, stops = 0
            for (n, (play, interceptor, offense, start)) in samples.enumerated() {
                var event = play
                event.pass?.interceptionStart = chart(start)
                let own = 100 - play.spot - (play.pass?.interceptionDepth ?? 0)
                for k in 0..<25 {
                    let seed = UInt64(n * 1000 + k)
                    let outcome = InterceptionPursuit.run(interceptor, offense: offense, event: event, own: own,
                                                          catchSeed: seed &* 31 &+ 7, chaseSeed: seed &* 17 &+ 3)
                    yards += outcome.yards
                    if outcome.chart.finish == .touchdown { scores += 1 }
                    if outcome.chart.pursuerID == play.targetID { stops += 1 }
                }
            }
            return (yards, scores, stops)
        }
        func moved(_ start: InterceptionStart, forward: Double, across: Double, pace: Double, drove: Bool) -> InterceptionStart {
            InterceptionStart(defenderID: start.defenderID, receiverForward: forward, receiverAcross: across,
                              receiverPace: pace, drove: drove)
        }
        // The receiver standing between the interceptor and the goal meets him at once.
        let between = replay { moved($0, forward: 1.2, across: 0.4, pace: 0, drove: false) }
        // The marker undercut a receiver who was still running away in stride.
        let past = replay { moved($0, forward: -3.5, across: 1, pace: 6.4, drove: true) }
        XCTAssertGreaterThan(between.targetStops, past.targetStops * 2)
        XCTAssertGreaterThan(past.yards, between.yards)
        XCTAssertGreaterThan(past.scores, between.scores)
        // The same spot with the receiver already settled lets him turn sooner.
        let settled = replay { moved($0, forward: -3.5, across: 1, pace: 0, drove: true) }
        XCTAssertGreaterThan(settled.targetStops, past.targetStops)
        XCTAssertLessThan(settled.yards, past.yards)
    }

    func testAFastReceiverCanMissAndRecoverForTheOnlyStopOnAnInterception() throws {
        let roster = Career(seed: 168817).clubs[0].players
        var receiver = try XCTUnwrap(roster.first { $0.position == .wr })
        var interceptor = try XCTUnwrap(roster.first { $0.position == .cb })
        receiver.skills.speed = 98
        interceptor.skills.speed = 42
        var pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 1.6, pressureTime: 2.4,
                                actionTime: 1.7, separated: false, pressured: false, result: .intercepted, yards: 0)
        pass.interceptionStart = InterceptionStart(defenderID: interceptor.id, receiverForward: 1.8, receiverAcross: 0,
                                                    receiverPace: 0, drove: false)
        var event = PlayEvent(id: 1, quarter: 1, seconds: 450, offenseID: 0, down: 1, toGo: 10, spot: 68,
                              kind: .interception, yards: 0)
        event.pass = pass
        event.targetID = receiver.id
        var secondEffort = 0
        for seed in UInt64(1)...768 {
            let outcome = InterceptionPursuit.run(interceptor, offense: [receiver], event: event, own: 30,
                                                  catchSeed: seed &* 31, chaseSeed: seed &* 17)
            if outcome.chart.recoveredToTackle == true {
                XCTAssertEqual(outcome.chart.pursuerID, receiver.id)
                XCTAssertEqual(outcome.chart.finish, .tackled)
                secondEffort += 1
            }
        }
        XCTAssertGreaterThan(secondEffort, 0)
    }

    func testAChaserHasToGatherAndReachAgainAfterMissing() throws {
        let receiver = try XCTUnwrap(Career(seed: 168817).clubs[0].players.first { $0.position == .wr })
        let first = InterceptionPursuit.Chaser(athlete: receiver, forward: 0, across: 0,
            reaction: 0, topSpeed: 9, acceleration: 5, wrap: 0.99)
        XCTAssertTrue(first.canReach(forward: 4, across: 0, at: 1.3))
        let recovering = first.afterMiss(forward: 4, across: 0, at: 1.3, seed: 64)
        XCTAssertEqual(recovering.misses, 1)
        XCTAssertGreaterThan(recovering.reaction, 1.75)
        XCTAssertFalse(recovering.canReach(forward: 4, across: 0, at: 1.5))
        XCTAssertTrue(recovering.canReach(forward: 7, across: 0, at: recovering.reaction + 1.5))
        XCTAssertNotEqual(recovering.wrap, first.wrap)
        XCTAssertEqual(first.afterMiss(forward: 4, across: 0, at: 1.3, seed: 64).wrap, recovering.wrap)
        let missedAgain = recovering.afterMiss(forward: 7, across: 0, at: 4, seed: 64)
        XCTAssertEqual(missedAgain.misses, 2)
        XCTAssertNotEqual(missedAgain.wrap, recovering.wrap)
    }

    func testTheStartComesFromTheMarkersLeverageAndTheReceiversStride() throws {
        let players = Career(seed: 168817).clubs[0].players
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        var undercuts = 0, inFront = 0, inStride = 0
        for seed in UInt64(1)...400 {
            for (air, vertical) in [(8, false), (14, false), (24, true)] {
                let lead = Double(seed % 7) * 0.15 - 0.45
                let start = InterceptionStart.chart(receiver: receiver, marker: corner, shell: .quarters, air: air,
                    vertical: vertical, lead: lead, placement: 1.2, pattern: nil, breaksAtMarker: false, seed: seed)
                let leverage = FieldCatchPoint.markerLeverage(receiver: receiver, defender: corner, shell: .quarters, air: air,
                                                              vertical: vertical, lead: lead, seed: seed)
                // The receiver is exactly as far from the ball as the marker was from him when it arrived.
                XCTAssertEqual(hypot(start.receiverForward, start.receiverAcross), leverage.room, accuracy: 1e-9)
                XCTAssertEqual(start.drove, leverage.sawFlight)
                XCTAssertEqual(start.defenderID, corner.id)
                XCTAssertGreaterThanOrEqual(start.receiverPace, 0)
                if start.undercut { undercuts += 1; XCTAssertLessThan(start.receiverForward, 0) }
                if start.receiverForward > 0.3 { inFront += 1 }
                if start.receiverPace > 5 { inStride += 1 }
            }
        }
        XCTAssertGreaterThan(undercuts, 0)
        XCTAssertGreaterThan(inFront, 0)
        XCTAssertGreaterThan(inStride, 0)
        // Older tape has no charted start and stays unknown.
        let pass = PassEvidence(lookedDeep: false, target: .underneath, routeTime: 1.6, pressureTime: 2.4,
                                actionTime: 1.7, separated: false, pressured: false, result: .intercepted, yards: 0)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pass)) as? [String: Any])
        json["interceptionStart"] = nil
        XCTAssertNil(try JSONDecoder().decode(PassEvidence.self, from: JSONSerialization.data(withJSONObject: json)).interceptionStart)
    }

    func testTheInterceptorsSpeedAndThePursuersSpeedChangeTheSameReturn() throws {
        let samples = try markerPicks(40)
        func yards(speed: Double?, chasers: Double?) -> Int {
            var total = 0
            for (n, (play, interceptor, offense, _)) in samples.enumerated() {
                var runner = interceptor
                if let speed { runner.skills.speed = speed }
                let pursuit = offense.map { player -> Athlete in
                    var player = player
                    if let chasers { player.skills.speed = chasers }
                    return player
                }
                for k in 0..<25 {
                    let seed = UInt64(n * 1000 + k)
                    let own = 100 - play.spot - (play.pass?.interceptionDepth ?? 0)
                    total += InterceptionPursuit.run(runner, offense: pursuit, event: play, own: own,
                                                     catchSeed: seed &* 31 &+ 7, chaseSeed: seed &* 17 &+ 3).yards
                }
            }
            return total
        }
        XCTAssertGreaterThan(yards(speed: 92, chasers: nil), yards(speed: 55, chasers: nil))
        XCTAssertGreaterThan(yards(speed: nil, chasers: 50), yards(speed: nil, chasers: 90))
    }
}
