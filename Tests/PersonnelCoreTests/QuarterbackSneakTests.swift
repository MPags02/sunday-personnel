import XCTest
@testable import PersonnelCore

final class QuarterbackSneakTests: XCTestCase {
    func testLegacyCarriesStayUnclassifiedAndTheNamedCallerOwnsThePreference() throws {
        var old = PlayEvent(id: 7, quarter: 1, seconds: 60, offenseID: 0, down: 3, toGo: 1, spot: 72,
                            kind: .run, yards: 1)
        old.carrierID = 5
        let archived = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(old))
        XCTAssertNil(archived.sneak)
        XCTAssertNil(archived.rushingType)
        XCTAssertTrue(archived.film(name: String.init).result.hasPrefix("Run"))
        enum EarlierType: String, Codable { case handoff = "Other handoffs" }
        struct EarlierUsage: Decodable { let runs: [EarlierType: RushProduction] }
        var usage = RushUsage()
        usage.recordCarry(.handoff, play: old)
        usage.recordCarry(.sneak, play: old)
        let saved = try PropertyListEncoder().encode(usage)
        let olderClient = try PropertyListDecoder().decode(EarlierUsage.self, from: saved)
        XCTAssertEqual(olderClient.runs[.handoff]?.carries, 1)
        XCTAssertEqual(try PropertyListDecoder().decode(RushUsage.self, from: saved), usage)
        var career = Career(seed: 78450)
        let team = career.openings[0]
        try career.acceptJob(team)
        let caller = try XCTUnwrap(career.staffOffice?.offensiveCaller(at: team))
        career.clubs[team].plan.sneakPreference = nil
        XCTAssertEqual(career.weeklyPlan(for: team, against: (team+1)%32).team.plan.sneakPreference, caller.sneakPreference)
    }

    func testCallAndFinishUseTheCenterAndQuarterbackAtTheSnap() throws {
        let clubs = Career(seed: 78450).clubs
        var home = clubs[7]
        home.plan.sneakPreference = 0.9
        home.plan.offense = .zone
        var carries = 0, sawScore = false, sawStop = false
        for seed in 74311..<74471 {
            var sim = try FootballGame(home: home, away: clubs[19], seed: UInt64(seed))
            let game = sim.finish()
            for play in game.events {
                guard let s = play.sneak else { continue }
                carries += 1
                XCTAssertTrue(QuarterbackSneak.eligible(down: play.down, toGo: play.toGo, yardsToGoal: 100-play.spot))
                XCTAssertEqual(play.rushingType, .sneak)
                XCTAssertEqual(play.offensiveUnit.first, play.carrierID)
                XCTAssertEqual(play.offensiveUnit[4], s.centerID)
                XCTAssertTrue([play.offensiveUnit[3],play.offensiveUnit[5]].contains(s.guardID))
                XCTAssertTrue([play.defensiveUnit[1],play.defensiveUnit[2]].contains(s.defenderID))
                XCTAssertNil(play.readOption)
                XCTAssertNil(play.runRead)
                XCTAssertNil(play.chartedHandoff)
                XCTAssertEqual(play.shortYardage?.blockerID, s.centerID)
                XCTAssertEqual(play.shortYardage?.track, .inside)
                let film = play.film(name: String.init)
                XCTAssertTrue(film.result.hasPrefix("QB sneak"))
                XCTAssertTrue(film.chart.contains { $0.label == "Inside block" && $0.value.contains(String(s.guardID)) })
                if let contact = s.firstContact { XCTAssertTrue(play.defensiveUnit.contains(contact.defenderID)) }
                if play.points >= 6 && play.scoringTeam == play.offenseID { sawScore = true; XCTAssertNil(s.firstContact) }
                if play.toGo > play.yards && play.kind == .run { sawStop = true; XCTAssertNotNil(s.firstContact) }
            }
            for (id,line) in game.players {
                let plays = game.events.filter { $0.sneak != nil && $0.carrierID == id }
                XCTAssertEqual(line.rushUsage?.runs[.sneak]?.carries ?? 0, plays.count)
                XCTAssertEqual(line.rushUsage?.runs[.sneak]?.yards ?? 0, plays.reduce(0) { $0+$1.yards })
                XCTAssertEqual(line.rushUsage?.runs[.sneak]?.contacts ?? 0, plays.filter { $0.firstRunContact != nil }.count)
                if !plays.isEmpty {
                    let zoneCarries = game.events.filter {
                        $0.carrierID == id && $0.runRead != nil && $0.handoffConcept == .wideZone
                            && ($0.kind == .run || $0.kind == .fumble)
                    }
                    XCTAssertEqual(line.film?.assignments?.wideZone ?? 0, zoneCarries.count)
                    if line.film?.assignments?.carries == plays.count {
                        XCTAssertFalse(line.supportingFacts(at: .qb).contains { $0.contains("designed carries") })
                    }
                }
            }
        }
        XCTAssertGreaterThan(carries, 30)
        XCTAssertTrue(sawScore && sawStop)
    }

    func testTheSneakMustReachTheGoalLineBeforeItScores() throws {
        let clubs = Career(seed: 78450).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[7]), defenders: try AvailableRoster(clubs[19]),
                              nickel: false, heavy: true, targetDraw: 0.2, leftEdge: true,
                              offensiveWear: [:], defensiveWear: [:])
        let gap = QuarterbackSneak.Gap(in: group, left: true)
        var stoppedShort = 0, reached = 0
        for seed: UInt64 in 0..<250 {
            var fieldDraw = RandomSource(seed: seed), goalDraw = fieldDraw
            let field = QuarterbackSneak.run(group: group, gap: gap, pinched: true, yardsToGoal: 40, draw: &fieldDraw)
            let goal = QuarterbackSneak.run(group: group, gap: gap, pinched: true, yardsToGoal: 1, draw: &goalDraw)
            XCTAssertEqual(fieldDraw.state, goalDraw.state)
            if goal.yards != field.yards {
                XCTAssertEqual(field.yards, 1)
                XCTAssertEqual(goal.yards, 0)
                XCTAssertEqual(goal.evidence.firstContact?.defenderID, gap.tackle.id)
                stoppedShort += 1
            }
            if goal.yards >= 1 {
                XCTAssertNil(goal.evidence.firstContact)
                reached += 1
            }
        }
        XCTAssertGreaterThan(stoppedShort, 0)
        XCTAssertGreaterThan(reached, 0)
    }

    func testArmsDoNotMoveThePileAndTheEdgeIsNotTheInsideDefender() throws {
        let c = Career(seed: 78450), away = c.clubs[19]
        func group(arm: Double, center: Double, tackle: Double) throws -> Formation {
            var home = c.clubs[7], other = away
            for i in home.players.indices {
                if home.players[i].position == .qb { home.players[i].skills.power = arm }
                if home.players[i].position == .c || home.players[i].position == .og {
                    home.players[i].skills.power = center; home.players[i].skills.technique = center
                }
            }
            for i in other.players.indices where other.players[i].position == .dt {
                other.players[i].skills.power = tackle; other.players[i].skills.technique = tackle
            }
            return Formation(attackers: try AvailableRoster(home), defenders: try AvailableRoster(other), nickel: false,
                             heavy: true, targetDraw: 0.2, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        }
        let a = try group(arm: 48, center: 74, tackle: 74), b = try group(arm: 94, center: 74, tackle: 74)
        let stout = try group(arm: 48, center: 54, tackle: 91), push = try group(arm: 48, center: 91, tackle: 54)
        func yards(_ g: Formation, _ seed: Int) -> Int {
            var draw = RandomSource(seed: UInt64(seed))
            let gap = QuarterbackSneak.Gap(in: g, left: true)
            XCTAssertNotEqual(gap.tackle.id, g.edge.id)
            return QuarterbackSneak.run(group: g, gap: gap, pinched: true, yardsToGoal: 30, draw: &draw).yards
        }
        let neutral = (0..<100).map { yards(a,$0) }
        XCTAssertEqual(neutral, (0..<100).map { yards(b,$0) })
        XCTAssertLessThan((0..<100).map { yards(stout,$0) }.reduce(0,+), neutral.reduce(0,+))
        XCTAssertGreaterThan((0..<100).map { yards(push,$0) }.reduce(0,+), neutral.reduce(0,+))
        XCTAssertTrue(QuarterbackSneak.eligible(down: 1,toGo: 1,yardsToGoal: 1))
        XCTAssertTrue(QuarterbackSneak.eligible(down: 4,toGo: 1,yardsToGoal: 75))
        XCTAssertFalse(QuarterbackSneak.eligible(down: 4,toGo: 2,yardsToGoal: 2))
        XCTAssertFalse(QuarterbackSneak.eligible(down: 2,toGo: 1,yardsToGoal: 11))
        XCTAssertFalse(QuarterbackSneak.clockAllowsGoalRun(quarter: 4, seconds: 19, timeouts: 0, down: 2, playoff: false))
        XCTAssertFalse(QuarterbackSneak.clockAllowsGoalRun(quarter: 5, seconds: 19, timeouts: 0, down: 2, playoff: false))
        XCTAssertTrue(QuarterbackSneak.clockAllowsGoalRun(quarter: 4, seconds: 19, timeouts: 1, down: 2, playoff: false))
        XCTAssertTrue(QuarterbackSneak.clockAllowsGoalRun(quarter: 4, seconds: 19, timeouts: 0, down: 4, playoff: false))

        var draw = RandomSource(seed: 57)
        let gap = QuarterbackSneak.Gap(in: a, left: true)
        let snap = QuarterbackSneak.run(group: a, gap: gap, pinched: true, yardsToGoal: 60, draw: &draw)
        var keeper = PlayEvent(id: 0, quarter: 1, seconds: 180, offenseID: 7, down: 3, toGo: 1, spot: 40,
                               kind: .run, yards: snap.yards)
        keeper.sneak = snap.evidence
        keeper.carrierID = a.passer.id
        var give = keeper
        give.sneak = nil
        give.carrierID = a.back.id
        func quarterbackExposure(_ play: PlayEvent) -> Int {
            (0..<1_000).filter { n in
                InGameInjury.player(in: a.offense, offense: true, passer: a.passer.id,
                                   play: play, draw: Double(n)/1_000).id == a.passer.id
            }.count
        }
        XCTAssertGreaterThan(quarterbackExposure(keeper), quarterbackExposure(give))
    }
}
