import XCTest
@testable import PersonnelCore

final class PlayFilmTests: XCTestCase {
    func testInterceptionReturnRetainsChartedZeroAndUnchartedLegacyYards() throws {
        var play = PlayEvent(id: 127, quarter: 4, seconds: 497, offenseID: 0, down: 3, toGo: 8,
                             spot: 33, kind: .interception, yards: 0)
        play.detail = "Interception."
        let legacy = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
        XCTAssertEqual(legacy.filmYards, "Not recorded")
        XCTAssertEqual(legacy.film(name: String.init).result, "Interception")
        for gain in [0, 11] {
            play.returnYards = gain
            XCTAssertEqual(play.filmYards, "\(gain) return")
            XCTAssertEqual(play.film(name: String.init).result, "Interception · \(gain)-yard return")
            XCTAssertEqual(play.film(name: String.init, returnDistanceInColumn: true).result, "Interception")
            XCTAssertEqual(play.yards, 0)
        }
        play.points = 6
        play.scoringTeam = 3
        play.returnYards = 42
        XCTAssertEqual(play.filmYards, "42 return")
        XCTAssertEqual(play.film(name: String.init).result, "Interception · touchdown · 42-yard return")
    }

    func testPuntFilmShowsReceivingPositionAndOnlyRecordedCredits() throws {
        var punt = PlayEvent(id: 8, quarter: 2, seconds: 334, offenseID: 2, down: 4, toGo: 10,
                             spot: 42, kind: .punt, yards: 50)
        punt.carrierID = 4013
        punt.detail = "Ahmad Gao called for a fair catch at his own 8 with Francisco Ross closing."
        let oldData = try PropertyListEncoder().encode(punt)
        let legacy = try PropertyListDecoder().decode(PlayEvent.self, from: oldData)
        let name = { (id: Int) in String(id) }
        let oldFilm = legacy.film(name: name)
        XCTAssertEqual(oldFilm.credits.map(\.line), ["Receiving spot: Own 8 · 50 yd net"])
        XCTAssertTrue(oldFilm.chart.contains { $0.label == "Original call" && $0.value.contains("Francisco Ross") })

        punt.puntFairCatch = PuntFairCatch(receiverID: 44, gunnerID: 246)
        XCTAssertEqual(punt.film(name: name).credits.map(\.line), ["Receiving spot: Own 8 · 50 yd net", "Fair catch: 44", "Closing gunner: 246"])
        XCTAssertNil(punt.returnerID)
        XCTAssertNil(punt.puntStopID)

        var touchback = punt
        touchback.spot = 49
        touchback.yards = 51
        touchback.puntFairCatch = nil
        touchback.detail = ""
        XCTAssertEqual(touchback.film(name: name).result, "Punt · touchback")
        XCTAssertEqual(touchback.film(name: name).credits.map(\.line), ["Receiving spot: Own 20 · 31 yd net"])

        var returned = punt
        returned.puntFairCatch = nil
        returned.detail = ""
        returned.returnerID = 44
        returned.returnYards = 45
        XCTAssertEqual(returned.film(name: name).credits.map(\.line), ["Receiving spot: Opponent 47 · 5 yd net", "Returner: 44"])
        returned.returnYards = 92
        returned.points = 7
        XCTAssertEqual(returned.film(name: name).credits.map(\.line), ["Returner: 44"])
        XCTAssertTrue(returned.film(name: name).chart.contains { $0.line == "Net punt: -42 yd" })
        XCTAssertTrue(returned.film(name: name).result.contains("touchdown"))

        for kind in [PlayKind.fumble, .kickoff] {
            returned.kind = kind
            XCTAssertNil(returned.puntFieldPosition)
            XCTAssertFalse(returned.film(name: name).credits.contains { $0.label == "Receiving spot" || $0.label == "Net punt" })
        }
    }

    func testSackOnlyPasserHasACompletePassingLine() {
        var quarterback = PlayerLine()
        quarterback.sacksTaken = 1
        XCTAssertEqual(quarterback.boxSummary, "0/0 passing · 0 yd · 0 TD · 0 INT · 1 sack taken")

        var defender = PlayerLine()
        defender.defensiveSacks = 1
        XCTAssertFalse(defender.boxSummary.contains("passing"))
    }

    func testPressureCoverageAndBreakupsFollowTheActualThrow() throws {
        let career = Career(seed: 211)
        let name = career.filmNameLookup()
        var seen = Set<String>()
        var missedThrowBreakups = Set<MissedThrowBreakup>()
        for seed in 1...192 {
            let home = career.clubs[seed % 32], away = career.clubs[(seed + 7) % 32]
            var simulation = try FootballGame(home: home, away: away, seed: UInt64(seed))
            var freeZoneDefenders: [Int: Set<Int>] = [:]
            var routeSupport: [Int: RouteSupportAssignments] = [:]
            simulation.observePass = { _, snap, matchup, _ in
                freeZoneDefenders[snap] = Set(matchup.catchHelp?.pursuers.map { $0.defender.id } ?? [])
                routeSupport[snap] = matchup.routeSupport
            }
            let game = simulation.finish()
            let teamBreakups = game.events.compactMap { $0.pass?.breakupByID }
            let tippedToTeammate = game.events.filter { $0.kind == .interception && $0.pass?.lineDeflection.map { $0.batterID != $0.catcherID } == true }
            XCTAssertEqual(game.players.values.reduce(0) { $0 + ($1.passBreakups ?? 0) }, teamBreakups.count + tippedToTeammate.count)
            XCTAssertEqual(game.players.values.reduce(0) { $0 + ($1.interceptionsMade ?? 0) }, game.events.filter { $0.kind == .interception }.count)
            for play in game.events {
                guard let pass = play.pass else { continue }
                let defense = play.offenseID == home.id ? away.id : home.id
                let film = play.film(name: name)
                let rows = Dictionary(uniqueKeysWithValues: film.credits.map { ($0.label, $0.value) })
                let chart = Dictionary(uniqueKeysWithValues: film.chart.map { ($0.label, $0.value) })
                XCTAssertEqual(rows["Pressure"], play.chartedPressureRusherID.map(name))
                let defender = pass.target == .outlet ? pass.outletCoverage?.defenderID : (pass.target == nil ? nil : (pass.secondRead?.targeted == true ? pass.secondRead?.defenderID : play.coverID))
                XCTAssertEqual(rows["In coverage"] ?? chart["In coverage"], defender.map(name))
                if let tip = pass.lineDeflection {
                    // Batted at the line (#126): the ball never reached the coverage.
                    XCTAssertNil(pass.catchPointDefenderID)
                    if play.kind == .interception {
                        XCTAssertEqual(tip.catcherID, play.defenderID)
                        XCTAssertNil(pass.breakupByID)
                        if tip.batterID != tip.catcherID { XCTAssertEqual(chart["Tipped at the line"], name(tip.batterID)) }
                    } else {
                        XCTAssertEqual(play.kind, .incompletion)
                        XCTAssertEqual(pass.breakupByID, tip.batterID)
                        XCTAssertEqual(pass.breakupContact, .line)
                        XCTAssertEqual(rows["Breakup"], name(tip.batterID))
                        XCTAssertTrue(film.result.hasPrefix("Batted at the line"))
                    }
                    XCTAssertEqual(BoxStat.passesDefended.contribution(play, for: defense), 1)
                    continue
                }
                if play.kind == .interception {
                    XCTAssertEqual(pass.catchPointDefenderID ?? defender, play.defenderID)
                    XCTAssertEqual(rows["Interception"], play.defenderID.map(name))
                    XCTAssertEqual(BoxStat.passesDefended.contribution(play, for: defense), 1)
                    if pass.pressured { seen.insert("pressured interception") }
                }
                if pass.target == .outlet && defender != play.coverID { seen.insert("switch to outlet defender") }
                if let credited = pass.breakupByID {
                    if let pursuit = pass.missedThrowBreakup {
                        XCTAssertEqual(pass.catchPointDefenderID, credited)
                        XCTAssertEqual(pass.catchable, false)
                        XCTAssertEqual(pass.breakupContact, .ball)
                        XCTAssertNil(pass.interceptionAttemptID)
                        XCTAssertNotEqual(pass.target, .outlet)
                        XCTAssertNil(pass.screen)
                        XCTAssertNotEqual(pass.bracket?.receiverID, play.targetID)
                        XCTAssertTrue(play.defensiveUnit.contains(credited))
                        switch pursuit {
                        case .trackedMarker:
                            XCTAssertEqual(credited, defender)
                            XCTAssertEqual(chart["Breakup read"], "Marker tracked the throw")
                        case .supportingSafety:
                            let assigned = routeSupport[play.id]
                            let support: RouteSupport?
                            if pass.secondRead?.targeted == true {
                                support = pass.lookedDeep ? assigned?.secondAfterDeep : assigned?.secondAfterShort
                            } else {
                                support = pass.target == .downfield ? assigned?.deep : assigned?.short
                            }
                            XCTAssertEqual(credited, support?.defender.id)
                            XCTAssertFalse(freeZoneDefenders[play.id]?.contains(credited) == true)
                            XCTAssertEqual(chart["Breakup read"], "Safety closed on the throw")
                        }
                        if missedThrowBreakups.insert(pursuit).inserted {
                            let saved = try JSONEncoder().encode(pass)
                            XCTAssertEqual(try JSONDecoder().decode(PassEvidence.self, from: saved), pass)
                        }
                    } else if freeZoneDefenders[play.id]?.contains(credited) == true {
                        // A free zone can play the inaccurate ball away from the intended catch point.
                        XCTAssertEqual(pass.catchable, false)
                        XCTAssertEqual(pass.breakupContact, .ball)
                        XCTAssertNil(pass.interceptionAttemptID)
                        XCTAssertTrue(play.defensiveUnit.contains(credited))
                    } else {
                        XCTAssertEqual(credited, pass.catchPointDefenderID ?? defender)
                    }
                    XCTAssertEqual(rows["Breakup"], pass.breakupByID.map(name))
                    XCTAssertEqual(rows["In coverage"], pass.breakupByID == defender ? nil : defender.map(name))
                    XCTAssertNotNil(pass.breakupContact)
                    XCTAssertEqual(pass.result, .incomplete)
                    XCTAssertNotEqual(pass.drop, true)
                    if pass.targetOpen == true {
                        XCTAssertEqual(pass.breakupContact, .ball)
                        if pass.breakupByID == defender, pass.missedThrowBreakup == nil {
                            // The marker reached the ball: an off-target throw he failed to secure,
                            // or a catchable ball he knocked away from his side of the receiver.
                            XCTAssertEqual(pass.catchPointDefenderID, defender)
                            XCTAssertEqual(pass.catchable, false)
                            if pass.interceptionAttemptID != nil {
                                XCTAssertEqual(pass.interceptionAttemptID, defender)
                                XCTAssertEqual(chart["Interception chance"], defender.map { "\(name($0)) · knocked away" })
                                seen.insert("covering defender reached off-target pass")
                            } else {
                                XCTAssertNil(chart["Interception chance"])
                                seen.insert("covering defender knocked away a catchable pass")
                            }
                        } else {
                            XCTAssertNil(pass.interceptionAttemptID)
                        }
                    } else {
                        XCTAssertEqual(pass.targetOpen, false)
                    }
                    XCTAssertEqual(BoxStat.passesDefended.contribution(play, for: defense), 1)
                    XCTAssertNil(BoxStat.passesDefended.contribution(play, for: play.offenseID))
                    seen.insert(pass.target == .outlet ? "outlet breakup" : "primary breakup")
                }
                if pass.breakupByID == nil { XCTAssertNil(pass.missedThrowBreakup) }
                if pass.drop == true { XCTAssertNil(pass.breakupByID); seen.insert("drop") }
                if pass.result == .sacked { XCTAssertNil(rows["In coverage"]); seen.insert("sack") }
                XCTAssertFalse(film.result.contains(pass.observation))
            }
        }
        XCTAssertEqual(seen, ["pressured interception", "switch to outlet defender", "primary breakup", "outlet breakup", "drop", "sack",
                              "covering defender reached off-target pass", "covering defender knocked away a catchable pass"])
        XCTAssertEqual(missedThrowBreakups, [.trackedMarker, .supportingSafety])
    }

    func testProgressionsRecordOnlyReachedWindowsAndSurviveSaving() throws {
        let career = Career(seed: 211)
        var outcomes = Set<String>()
        for seed in 1...18 {
            var sim = try FootballGame(home: career.clubs[seed], away: career.clubs[seed + 7], seed: UInt64(seed))
            let game = sim.finish()
            var receiver = [Int: SecondRouteWork](), defender = receiver
            var passers = [Int: ProgressionWork]()
            for play in game.events {
                guard let pass = play.pass, let read = pass.secondRead else { continue }
                let qb = try XCTUnwrap(play.passerID)
                XCTAssertFalse(pass.separated)
                XCTAssertNotEqual(read.receiverID, play.firstReadID)
                XCTAssertNotEqual(read.defenderID, play.coverID)
                XCTAssertNotEqual(read.receiverID, pass.pickup?.playerID)
                XCTAssertTrue(play.offensiveUnit.contains(read.receiverID))
                XCTAssertTrue(play.defensiveUnit.contains(read.defenderID))
                XCTAssertFalse(read.deep && 100 - play.spot < 12)
                XCTAssertEqual(BoxStat.progressions.contribution(play, for: play.offenseID), 1)
                var qbWork = passers[qb, default: ProgressionWork()]
                qbWork.decisions += 1
                var timing = qbWork.timing ?? PocketTimingSample()
                timing.reads += 1
                if read.open == nil { timing.interrupted += 1 }
                if read.open == true && !pass.chartedPressure { timing.cleanWindows += 1 }
                qbWork.timing = timing
                if pass.chartedPressure { qbWork.pressures += 1 }
                if read.targeted {
                    qbWork.secondThrows += 1
                    XCTAssertEqual(play.targetID, read.receiverID)
                    XCTAssertEqual(play.targetDefender, read.defenderID)
                    XCTAssertNotNil(read.open)
                }
                passers[qb] = qbWork
                guard let open = read.open else {
                    XCTAssertTrue(pass.pressured)
                    XCTAssertLessThan(pass.decisionTime, read.readyTime)
                    if play.kind == .sack { outcomes.insert("rush cut off second read") }
                    continue
                }
                XCTAssertGreaterThanOrEqual(pass.decisionTime, read.readyTime)
                let caught = read.targeted && play.kind == .completion
                if caught && open { outcomes.insert("found open receiver") }
                if !open && pass.target == .outlet { outcomes.insert("checked down after two reads") }
                let assignment = SecondRouteWork(reads: 1, openings: open ? 1 : 0, targets: read.targeted ? 1 : 0,
                                                 catches: caught ? 1 : 0, expectedOpenHundredths: read.expectedOpenHundredths)
                receiver[read.receiverID, default: SecondRouteWork()].add(assignment)
                defender[read.defenderID, default: SecondRouteWork()].add(assignment)
            }
            let restored = try PropertyListDecoder().decode(GameRecord.self, from: PropertyListEncoder().encode(game))
            XCTAssertEqual(restored.events, game.events)
            XCTAssertEqual(restored.players.compactMapValues { $0.film?.assignments?.secondRoutes }, receiver)
            XCTAssertEqual(restored.players.compactMapValues { $0.film?.assignments?.secondCoverage }, defender)
            XCTAssertEqual(restored.players.compactMapValues { $0.film?.assignments?.progressions }, passers)
        }
        XCTAssertEqual(outcomes, ["rush cut off second read", "found open receiver", "checked down after two reads"])
    }

    func testOlderOutletWithNoRecordedDefenderDoesNotBorrowTheDeepSafety() throws {
        var play = PlayEvent(id: 9, quarter: 4, seconds: 59, offenseID: 1, down: 3, toGo: 9, spot: 38, kind: .incompletion, yards: 0)
        play.targetID = 11
        play.firstReadID = 12
        play.coverID = 99
        play.rusherID = 27
        play.pass = PassEvidence(lookedDeep: true, target: .outlet, routeTime: 3, pressureTime: 2, actionTime: 2,
                                 separated: false, pressured: true, result: .incomplete, yards: 0)
        let old = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play))
        let film = old.film(name: { "Player \($0)" })
        XCTAssertEqual(film.credits.map(\.line), ["Target: Player 11", "Pressure: Player 27"])
        XCTAssertFalse(film.credits.contains { $0.label == "Breakup" })
        XCTAssertNil(old.pass?.secondRead)
        XCTAssertNil(BoxStat.progressions.contribution(old, for: old.offenseID))
        XCTAssertTrue(film.chart.contains { $0.line == "QB decision: 2.00 s" })
    }
}
