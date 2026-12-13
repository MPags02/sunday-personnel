import XCTest
@testable import PersonnelCore

final class PuntChartTests: XCTestCase {
    func testPuntCallsChangeWithRoomTouchAndTheOnFieldLeg() throws {
        var punter = try XCTUnwrap(Career(seed: 61552).clubs[0].depth(at: .p).first)
        punter.skills.power = 82
        punter.skills.technique = 90
        let short = PuntFlight(punter: punter, toGoal: 44, directional: true)
        let deep = PuntFlight(punter: punter, toGoal: 79, directional: true)
        XCTAssertGreaterThan(short.placementChance, 0.85)
        XCTAssertLessThan(deep.placementChance, 0.04)
        XCTAssertLessThan(short.expectedFlight, deep.expectedFlight)
        XCTAssertLessThan(short.expectedReceivingStart, 20)
        XCTAssertTrue((6...12).contains(short.targetFromGoal))
        XCTAssertGreaterThanOrEqual(short.placement.upperBound, 44, "Even a practiced punt can reach the end zone")
        punter.skills.technique = 42
        let inaccurate = PuntFlight(punter: punter, toGoal: 44, directional: true)
        XCTAssertGreaterThan(inaccurate.placement.count, short.placement.count)
        punter.skills.power = 47
        let shortLeg = PuntFlight(punter: punter, toGoal: 79, directional: true)
        XCTAssertLessThan(shortLeg.expectedFlight, deep.expectedFlight)
    }

    /// #206: a directional staff aims for the sideline; it does not lose open-field carry on every kick.
    /// Its short-field pin punts and its choice to pin stay as they were.
    func testADirectionalStaffKeepsThePuntersOpenFieldCarry() throws {
        var punter = try XCTUnwrap(Career(seed: 61552).clubs[0].depth(at: .p).first)
        punter.skills.power = 70
        punter.skills.technique = 70
        for toGoal in [62, 70, 79, 90] {
            let directional = PuntFlight(punter: punter, toGoal: toGoal, directional: true)
            let distance = PuntFlight(punter: punter, toGoal: toGoal, directional: false)
            XCTAssertEqual(directional.drive, distance.drive)
            XCTAssertGreaterThan(directional.placementChance, distance.placementChance)
        }
        // The pin punt still aims eight and a half yards inside the punter's carry, four more than a distance staff.
        let full = 38.5 + punter.skills.power * 0.17
        let pin = PuntFlight(punter: punter, toGoal: 70, directional: true)
        let other = PuntFlight(punter: punter, toGoal: 70, directional: false)
        XCTAssertEqual(pin.targetFromGoal, 70 - Int((full - 8.5).rounded()))
        XCTAssertEqual(other.targetFromGoal, 70 - Int((full - 4.5).rounded()))
        // Near the goal line both staffs aim at the same spot.
        XCTAssertEqual(PuntFlight(punter: punter, toGoal: 44, directional: true).targetFromGoal,
                       PuntFlight(punter: punter, toGoal: 44, directional: false).targetFromGoal)
    }

    func testOptionalPuntLandmarkDoesNotChangeRecordedResultOrInventAnOlderCall() throws {
        var punt = PlayEvent(id: 0, quarter: 2, seconds: 340, offenseID: 1, down: 4, toGo: 8, spot: 55, kind: .punt, yards: 40)
        punt.carrierID = 77
        let old = try JSONDecoder().decode(PuntChart.self, from: Data(#"{"receivingClub":2,"kickingScore":3,"receivingScore":7}"#.utf8))
        punt.puntChart = old
        let before = punt.film(name: String.init)
        XCTAssertFalse(before.chart.contains { $0.label == "Punt target" })
        punt.puntChart?.targetFromGoal = 9
        let restored = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(punt))
        let after = restored.film(name: String.init)
        XCTAssertEqual(Array(after.chart.prefix(2).map(\.label)), ["Punt target", "Punter"])
        XCTAssertEqual(after.credits, before.credits)
        XCTAssertEqual(after.result, before.result)
        XCTAssertTrue(after.chart.contains { $0.line == "Punt target: Receiving team’s 9-yard line" })
    }

    func testNoReturnIsDistinctFromFairCatchTackleTouchbackAndUnnamedDeadBall() throws {
        var punt = PlayEvent(id: 0, quarter: 2, seconds: 3, offenseID: 8, down: 4, toGo: 9, spot: 50, kind: .punt, yards: 48)
        punt.carrierID = 851
        punt.offensiveUnit = [851, 833]
        punt.defensiveUnit = [312]
        punt.puntChart = PuntChart(receivingClub: 3, kickingScore: 7, receivingScore: 10,
                                    bounce: .init(landingSpot: 6, downedBy: 833), ending: .half)
        let film = punt.film(name: String.init, clubName: { "Club \($0)" })
        XCTAssertEqual(film.result, "Punt · downed · Halftime")
        XCTAssertEqual(film.credits.map(\.line), ["Receiving spot: Club 3 · Own 2 · 48 yd net", "Downed by: 833"])
        XCTAssertTrue(film.chart.contains { $0.line == "Score at kick: Club 8 7 · Club 3 10" })
        XCTAssertTrue(film.chart.contains { $0.line == "First bounce: Own 6" })
        var game = GameRecord(homeID: 8, awayID: 3)
        game.append(punt)
        XCTAssertEqual(game.players[833]?.puntsDowned, 1)
        XCTAssertNil(game.players[833]?.puntStops)
        XCTAssertNil(game.players[312]?.returns)
        XCTAssertEqual(game.players[851]?.punting?.insideTwenty, 1)
        XCTAssertEqual(game.players[851]?.punting?.net, 48)
        var season = PlayerLine()
        season.add(try XCTUnwrap(game.players[833]))
        let shown = [season.headline(at: .cb)] + season.supportingFacts(at: .cb)
        XCTAssertEqual(shown.filter { $0 == "1 punt downed in coverage" }.count, 1)
        let restored = try PropertyListDecoder().decode(GameRecord.self, from: PropertyListEncoder().encode(game))
        XCTAssertEqual(restored, game)

        punt.puntChart?.bounce = .init(landingSpot: 6, downedBy: nil)
        punt.puntChart?.ending = nil
        XCTAssertEqual(punt.film(name: String.init).result, "Punt · rolled dead")
        XCTAssertFalse(punt.film(name: String.init).credits.contains { $0.label == "Downed by" })
        punt.yards = 50
        XCTAssertEqual(punt.film(name: String.init).result, "Punt · touchback")
        XCTAssertEqual(punt.puntFieldPosition?.receivingSpot, 20)
        XCTAssertEqual(punt.puntFieldPosition?.netYards, 30)
        punt.puntChart = nil
        let legacy = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(punt))
        XCTAssertEqual(legacy.film(name: String.init).credits.map(\.line), ["Receiving spot: Own 20 · 30 yd net"])
        XCTAssertNil(legacy.puntChart)
    }

    func testLivePuntsReconcileScoringPossessionOfficialYardsAndIndividualCredits() throws {
        let career = Career(seed: 38111)
        var seen = Set<String>()
        // At least 192 games, and more until each kind of punt finish has appeared.
        for seed in 1...768 {
            if seed > 192 && seen.count == 4 { break }
            let home = career.clubs[seed % 32], away = career.clubs[(seed + 11) % 32]
            var sim = try FootballGame(home: home, away: away, seed: UInt64(seed))
            let game = sim.finish()
            var score = [home.id: 0, away.id: 0], downedBy: [Int:Int] = [:], punts: [Int:PuntingLine] = [:]
            for (i, e) in game.events.enumerated() {
                if e.kind == .punt {
                    let chart = try XCTUnwrap(e.puntChart), position = try XCTUnwrap(e.puntFieldPosition)
                    let receiver = e.offenseID == home.id ? away.id : home.id
                    XCTAssertEqual(chart.receivingClub, receiver)
                    XCTAssertEqual(chart.kickingScore, score[e.offenseID])
                    XCTAssertEqual(chart.receivingScore, score[receiver])
                    let punter = try XCTUnwrap(e.carrierID)
                    punts[punter,default:PuntingLine()].punts += 1
                    punts[punter,default:PuntingLine()].yards += e.yards
                    punts[punter,default:PuntingLine()].net += position.netYards
                    if position.receivingSpot < 20 { punts[punter,default:PuntingLine()].insideTwenty += 1 }
                    if let bounce = chart.bounce {
                        XCTAssertNil(e.returnerID)
                        XCTAssertNil(e.returnYards)
                        XCTAssertNil(e.puntFairCatch)
                        XCTAssertNil(e.puntStopID)
                        if e.spot + e.yards == 100 {
                            XCTAssertNil(bounce.downedBy)
                            // A hold at the line is marked off from the touchback spot (#590).
                            XCTAssertEqual(position.receivingSpot, e.kickReturnFoul?.enforcedSpot ?? 20)
                            seen.insert("rolled touchback")
                        } else if let scorer = bounce.downedBy {
                            XCTAssertTrue(e.offensiveUnit.contains(scorer))
                            XCTAssertFalse(e.defensiveUnit.contains(scorer))
                            downedBy[scorer,default:0] += 1
                            seen.insert("coverage downed")
                        } else { seen.insert("rolled dead") }
                    }
                    if e.points == 0 {
                        let next = (i + 1 < game.events.count) ? game.events[i + 1] : nil
                        if let next, next.kind != .kickoff {
                            // A return fumbled at the tackle restarts by the loose-ball rules from the receiving spot.
                            let late = (e.quarter == 2 || e.quarter == 4) && e.seconds <= 120
                            let restart = e.contactFumble.flatMap { $0.restart(fumbledAt: position.receivingSpot, fourthDownOrLate: late) }
                            var kickingRecovered = chart.muff?.lost == true, spot = position.receivingSpot
                            switch restart {
                            case let .offense(line)?: spot = line
                            case let .defense(line)?: (kickingRecovered, spot) = (true, line)
                            case .touchback?: (kickingRecovered, spot) = (true, 80)
                            default: break
                            }
                            XCTAssertEqual(next.offenseID, kickingRecovered ? e.offenseID : receiver)
                            XCTAssertEqual(next.spot, kickingRecovered ? 100 - spot : spot)
                            XCTAssertEqual(next.down, 1)
                            XCTAssertNil(chart.ending)
                        } else if next == nil { XCTAssertEqual(chart.ending, .game) }
                        else {
                            XCTAssertEqual(chart.ending, e.quarter == 2 ? .half : .overtime)
                            seen.insert("ending")
                        }
                    }
                }
                score[home.id, default: 0] += e.points(for: home.id)
                score[away.id, default: 0] += e.points(for: away.id)
            }
            XCTAssertEqual(game.players.compactMapValues(\.puntsDowned), downedBy)
            for (id, expected) in punts {
                let line = try XCTUnwrap(game.players[id]?.punting)
                XCTAssertEqual([line.punts,line.yards,line.net,line.insideTwenty], [expected.punts,expected.yards,expected.net,expected.insideTwenty])
            }
        }
        XCTAssertEqual(seen, ["rolled touchback", "coverage downed", "rolled dead", "ending"])
    }
}
