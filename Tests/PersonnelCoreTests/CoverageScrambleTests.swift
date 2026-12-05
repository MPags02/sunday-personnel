import XCTest
@testable import PersonnelCore

final class CoverageScrambleTests: XCTestCase {
    func testLaneAndTimeMustSurviveTheCoveredReads() {
        let clubs = Career(seed: 72251).clubs
        let offense = clubs[22], defense = clubs[15]
        var play = PassMatchup(quarterback: offense.depth(at: .qb)[0], receiver: offense.depth(at: .wr)[0],
                               outlet: offense.depth(at: .rb)[0], protection: 75, rush: 70, coverage: 75,
                               attack: .spread, shell: .quarters)
        play.rushPersonnel = (defense.depth(at: .edge)[0], defense.depth(at: .dt)[0])
        play.scrambleSupport = (defense.depth(at: .cb)[0], defense.depth(at: .lb)[0])
        play.scrambleSituation = ScrambleSituation(down: 2, distance: 7, mustKeepGoing: false)
        play.edgeWidth = 0.8
        func runs(_ matchup: PassMatchup, ready: Double = 2.8, edge: Double = 5.0, inside: Double = 6.8) -> Int {
            (0..<600).filter { seed in
                QuarterbackEscape.afterCoveredReads(matchup, ready: ready, depth: 5.0, edge: edge, inside: inside,
                    extra: .infinity, interiorFirst: false, seed: UInt64(seed)) != nil
            }.count
        }
        let mobile = runs(play)
        XCTAssertGreaterThan(mobile, 0)
        var slower = play
        slower.quarterback.skills.speed = 59
        XCTAssertLessThan(runs(slower), mobile)
        var aggressive = play
        aggressive.quarterback.style.risk = 1
        var cautious = play
        cautious.quarterback.style.risk = 0
        XCTAssertLessThan(runs(aggressive), runs(cautious))
        var thirdAndLong = play
        thirdAndLong.scrambleSituation = ScrambleSituation(down: 3, distance: 19, mustKeepGoing: false)
        XCTAssertLessThan(runs(thirdAndLong), mobile)
        var fourth = play
        fourth.finalPassingChance = true
        fourth.scrambleSituation = ScrambleSituation(down: 4, distance: 2, mustKeepGoing: false)
        XCTAssertGreaterThan(runs(fourth), 0)
        fourth.scrambleSituation = ScrambleSituation(down: 4, distance: 15, mustKeepGoing: false)
        XCTAssertEqual(runs(fourth), 0)
        var tight = play
        tight.edgeWidth = 0.08
        tight.interiorShade = true
        XCTAssertEqual(runs(tight), 0)
        XCTAssertEqual(runs(play, ready: 4.8, edge: 5.0), 0)
        XCTAssertEqual(runs(play, edge: 4.2, inside: 3.0), 0)
        play.scrambleSituation = ScrambleSituation(down: 2, distance: 7, mustKeepGoing: true)
        XCTAssertEqual(runs(play), 0)
    }

    func testRecordedRunWasAChoiceAfterCoveredReadsAndReconcilesAfterReload() throws {
        let league = Career(seed: 616121)
        var sawClean = 0, sawPressure = 0, sawThrow = 0, sawFirstReadRun = 0, sawOpenReadRun = 0
        for fixture in league.schedule.prefix(80) {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: UInt64(616_121_000 + fixture.id))
            var calls: [Int:(PassMatchup, UInt64)] = [:]
            game.observePass = { _, id, look, seed in calls[id] = (look, seed) }
            let book = game.finish()
            var rushes: [Int:Int] = [:]
            for play in book.events {
                guard let pass = play.pass, let (look, seed) = calls[play.id] else { continue }
                guard pass.ranFromCleanPocket == true else {
                    if pass.pressured && pass.result == .scrambled { sawPressure += 1 }
                    if !pass.pressured && !pass.separated && pass.secondRead?.open == false && pass.target != nil { sawThrow += 1 }
                    continue
                }
                sawClean += 1
                let id = try XCTUnwrap(play.carrierID)
                rushes[id, default: 0] += 1
                XCTAssertEqual(play.rushingType, .scramble)
                XCTAssertEqual(play.passerID,id)
                XCTAssertFalse(pass.pressured)
                XCTAssertLessThan(pass.decisionTime,pass.pressureTime)
                if pass.separated {
                    // An open short first read he passed up for a lane that gains clearly more (#393).
                    XCTAssertNil(pass.secondRead)
                    sawOpenReadRun += 1
                } else if let second = pass.secondRead {
                    // Either both reads stayed covered, or he never left a covered first read.
                    XCTAssertEqual(second.open, false)
                } else { sawFirstReadRun += 1 }
                XCTAssertNil(play.targetID)
                XCTAssertNil(play.defenderID)
                XCTAssertNil(play.sackAllowedBy)
                XCTAssertNil(play.readOption)
                XCTAssertNil(look.screen)
                if look.holdsOutlet != true && !pass.separated {
                    XCTAssertEqual(look.duties?.outletRead(receiver: look.outlet, shell: look.shell, learning: look.coverageLearning, seed: seed).chart.open, false)
                }
                var mustThrow = look
                mustThrow.scrambleSituation = ScrambleSituation(down: play.down, distance: play.toGo, mustKeepGoing: true)
                let ordinary = Passing.resolve(mustThrow, seed: seed)
                XCTAssertFalse(ordinary.pressured)
                XCTAssertNotEqual(ordinary.result, .scrambled)
                let restored = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
                let film = restored.film(name: league.filmNameLookup())
                XCTAssertTrue(film.result.hasPrefix("Clean-pocket scramble"))
                XCTAssertTrue(film.chart.contains { $0.label == "Escape lane" && $0.value.contains("yd deep") })
                // No rusher came free, but one still engaged can be within reach before he takes off (#242).
                XCTAssertEqual(film.credits.contains { $0.label == "Pressure" }, pass.chartedPressure)
                XCTAssertEqual(restored.pass?.observation, pass.separated ? "The first read was open, but the quarterback saw more room running."
                    : "The routes stayed covered. The quarterback found a lane before the rush arrived.")
                var legacy = restored
                legacy.pass?.cleanPocketRunDepth = nil
                XCTAssertTrue(legacy.film(name: league.filmNameLookup()).result.hasPrefix("QB scramble"))
                XCTAssertFalse(legacy.film(name: league.filmNameLookup()).chart.contains { $0.value.contains("Clean pocket") })
            }
            for (id, count) in rushes {
                let line = try XCTUnwrap(book.players[id])
                XCTAssertEqual(line.rushUsage?.cleanPocketRuns?.carries, count)
                let restored = try JSONDecoder().decode(PlayerLine.self, from: JSONEncoder().encode(line))
                XCTAssertEqual(restored.rushUsage?.cleanPocketRuns, line.rushUsage?.cleanPocketRuns)
                XCTAssertGreaterThanOrEqual(restored.rushUsage?.runs[.scramble]?.carries ?? 0, count)
            }
        }
        XCTAssertGreaterThan(sawClean, 0)
        XCTAssertGreaterThan(sawPressure, 0)
        XCTAssertGreaterThan(sawThrow, 0)
        XCTAssertGreaterThan(sawFirstReadRun, 0)
        XCTAssertLessThan(sawFirstReadRun, sawClean)
        XCTAssertGreaterThan(sawOpenReadRun, 0)
        XCTAssertLessThan(sawOpenReadRun, sawClean)
    }

    func testPasserWhoStaysOnACoveredFirstReadDecidesBeforeALateRush() {
        let clubs = Career(seed: 72251).clubs
        let offense = clubs[22], defense = clubs[15]
        var play = PassMatchup(quarterback: offense.depth(at: .qb)[0], receiver: offense.depth(at: .wr)[0],
                               outlet: offense.depth(at: .rb)[0], protection: 75, rush: 70, coverage: 75,
                               attack: .spread, shell: .quarters)
        play.rushPersonnel = (defense.depth(at: .edge)[0], defense.depth(at: .dt)[0])
        play.scrambleSupport = (defense.depth(at: .cb)[0], defense.depth(at: .lb)[0])
        play.scrambleSituation = ScrambleSituation(down: 2, distance: 7, mustKeepGoing: false)
        play.edgeWidth = 0.8
        func exits(impatient: Bool, ready: Double, edge: Double) -> [Double] {
            (0..<600).compactMap { seed in
                QuarterbackEscape.afterCoveredReads(play, ready: ready, depth: 5.0, edge: edge, inside: edge + 1.8,
                    extra: .infinity, interiorFirst: false, seed: UInt64(seed), impatient: impatient)?.decision
            }
        }
        // A first read that closes early leaves him time a full progression would have used up.
        let quick = exits(impatient: true, ready: 1.6, edge: 3.9)
        XCTAssertGreaterThan(quick.count, exits(impatient: false, ready: 1.6, edge: 3.9).count)
        XCTAssertTrue(quick.allSatisfy { $0 >= 1.6 + 0.25 && $0 < 3.9 })
        // He still needs the rush to hold past his decision.
        XCTAssertEqual(exits(impatient: true, ready: 1.6, edge: 1.8).count, 0)
    }

    func testCarefulPasserChecksDownToAnOpenOutletInsteadOfForcingACoveredRead() throws {
        let league = Career(seed: 313_313)
        var looks: [(PassMatchup, UInt64)] = []
        var checkdowns = 0, openOutlets = 0
        for fixture in league.schedule.prefix(60) {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: UInt64(313_313_000 + fixture.id))
            var calls: [Int:(PassMatchup, UInt64)] = [:]
            game.observePass = { _, id, look, seed in calls[id] = (look, seed) }
            for play in game.finish().events {
                guard let pass = play.pass, let call = calls[play.id], !pass.pressured, pass.screen == nil,
                      !pass.separated, pass.secondRead == nil else { continue }
                looks.append(call)
                let look = call.0
                guard look.holdsOutlet != true, look.duties?.outletRead(receiver: look.outlet, shell: look.shell,
                    learning: look.coverageLearning, seed: call.1).chart.open == true else { continue }
                openOutlets += 1
                if pass.target == .outlet { checkdowns += 1 }
            }
        }
        XCTAssertGreaterThan(looks.count, 200)
        // Most passers who stay on a covered read see an open outlet; a few gamblers still force it.
        XCTAssertGreaterThan(Double(checkdowns), Double(openOutlets) * 0.4)
        func outlets(awareness: Double, risk: Double) -> Int {
            looks.filter { look, seed in
                var call = look
                call.quarterback.skills.awareness = awareness
                call.quarterback.style.risk = risk
                let pass = Passing.resolve(call, seed: seed)
                return !pass.pressured && pass.target == .outlet
            }.count
        }
        XCTAssertGreaterThan(outlets(awareness: 85, risk: 0.5), outlets(awareness: 55, risk: 0.5))
    }
}
