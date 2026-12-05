import XCTest
@testable import PersonnelCore

final class ComplementaryRouteTests: XCTestCase {
    func testTightEndRunningCalledRouteRemainsAReadWhenTheBackIsAvailable() throws {
        let clubs = Career(seed: 6412).clubs
        let offense = try AvailableRoster(clubs[4]), defense = try AvailableRoster(clubs[8])
        var ordinaryEnd = 0, twoEnds = 0, firstReadBack = 0
        for heavy in [false, true] {
            for seed in UInt64(1)...384 {
                var draw = RandomSource(seed: seed)
                var formation = Formation(attackers: offense, defenders: defense, nickel: !heavy, heavy: heavy,
                    targetDraw: draw.unit(), leftEdge: false, offensiveWear: [:], defensiveWear: [:])
                formation.callBackfieldRoute(for: .quick, draw: &draw)
                let pattern = formation.complementaryPattern(for: .quick, excluding: nil, draw: &draw)
                let receiver = formation.offense[pattern.slot]
                let outlet = formation.secondaryReceiver(keptIn: false, draw: 0, reserved: receiver.id)
                XCTAssertNotEqual(outlet.id, receiver.id)
                XCTAssertNotEqual(outlet.id, formation.target.id)
                if receiver.position == .te {
                    if heavy { twoEnds += 1 } else { ordinaryEnd += 1 }
                }
                if formation.target.id == formation.back.id { firstReadBack += 1 }
            }
        }
        XCTAssertGreaterThan(ordinaryEnd, 0)
        XCTAssertGreaterThan(twoEnds, 0)
        XCTAssertGreaterThan(firstReadBack, 0)
    }

    func testDownfieldConceptDoesNotImplyTwentyMeasuredAirYards() throws {
        var pass = PassEvidence(lookedDeep: true, target: .downfield, routeTime: 2.7, pressureTime: 3.2,
                                actionTime: 2.8, separated: true, pressured: false, result: .caught, yards: 27)
        var play = PlayEvent(id: 1, quarter: 1, seconds: 210, offenseID: 0, down: 2, toGo: 10, spot: 42, kind: .completion, yards: 27)
        play.targetID = 9
        let names = { (id: Int) in "Player \(id)" }
        play.pass = pass
        let legacy = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(play))
        let old = legacy.film(name: names)
        XCTAssertTrue(old.result.hasSuffix("downfield route"))
        XCTAssertFalse(old.chart.contains { $0.label == "Target depth" || $0.label == "After catch" })
        for depth in [18, 20] {
            pass.targetAirYards = depth
            play.pass = pass
            let film = play.film(name: names)
            XCTAssertTrue(film.result.hasSuffix(depth == 20 ? "deep target" : "downfield route"))
            XCTAssertTrue(film.chart.contains { $0.line == "Target depth: \(depth) air yd" })
            XCTAssertTrue(film.chart.contains { $0.line == "After catch: \(27 - depth) yd" })
            XCTAssertEqual(BoxStat.deep.contribution(play, for: 0), 1)
        }
        XCTAssertEqual(BoxStat(rawValue: "Deep attempts")?.title, "Throws to downfield routes")
    }

    func testReleasedInteriorRoutesCanBeTheSecondReadWithTheirOwnDefender() throws {
        let career = Career(seed: 6412)
        let offense = try AvailableRoster(career.clubs[4]), defense = try AvailableRoster(career.clubs[8])
        for heavy in [false, true] {
            var selected = Set<Int>()
            for seed in 1...384 {
                var draw = RandomSource(seed: UInt64(seed))
                let formation = Formation(attackers: offense, defenders: defense, nickel: !heavy, heavy: heavy,
                                          targetDraw: draw.unit(), leftEdge: false, offensiveWear: [:], defensiveWear: [:])
                let safetyDown = seed.isMultiple(of: 3)
                let outlet = formation.secondaryReceiver(keptIn: seed.isMultiple(of: 2), draw: draw.unit())
                let duties = formation.coverageDuties(shell: .quarters, safetyDown: safetyDown, draw: &draw)
                let route = formation.progressionRoute(for: .quick, outlet: outlet, duties: duties, safetyDown: safetyDown, draw: &draw)
                let index = try XCTUnwrap(formation.offense.firstIndex(where: { $0.id == route.receiver.id }))
                selected.insert(index)
                XCTAssertNotEqual(route.receiver.id, formation.target.id)
                XCTAssertNotEqual(route.receiver.id, outlet.id)
                XCTAssertTrue(formation.defense.contains { $0.id == route.defender.id })
                XCTAssertFalse([duties.short.id, duties.deep.id, duties.outlet.id].contains(route.defender.id))
                if safetyDown { XCTAssertNotEqual(route.defender.id, formation.defense[9].id) }
            }
            XCTAssertEqual(selected, [7, 8, 9, 10])
        }
    }

    func testAnInteriorSecondThrowCreditsTheActualReceiverAndCoverDefender() throws {
        let career = Career(seed: 7517)
        var kinds = Set<Position>()
        var leadBackTargets = 0
        for seed in 1...64 {
            let offense = career.clubs[seed % 32], defense = career.clubs[(seed + 1) % 32]
            let people = Dictionary(uniqueKeysWithValues: (offense.players + defense.players).map { ($0.id, $0) })
            var simulation = try FootballGame(home: offense, away: defense, seed: UInt64(seed))
            for play in simulation.finish().events {
                guard let pass = play.pass, let next = pass.secondRead else { continue }
                XCTAssertNotEqual(next.receiverID, play.firstReadID)
                XCTAssertNotEqual(next.receiverID, pass.pickup?.playerID)
                if pass.target == .outlet { XCTAssertNotEqual(next.receiverID, play.targetID) }
                guard next.targeted else { continue }
                XCTAssertEqual(next.receiverID, play.targetID)
                XCTAssertEqual(next.defenderID, play.targetDefender)
                guard let slot = play.offensiveUnit.firstIndex(of: next.receiverID), [9, 10].contains(slot) else { continue }
                let position = try XCTUnwrap(people[next.receiverID]).position
                kinds.insert(position)
                if position == .rb {
                    XCTAssertEqual(slot, 10)
                    XCTAssertEqual(play.personnel?.offensivePackage?.usesLeadBack, true)
                    leadBackTargets += 1
                }
            }
        }
        XCTAssertTrue(kinds.isSuperset(of: [.te, .wr]))
        XCTAssertTrue(kinds.isSubset(of: [.te, .wr, .rb]))
        XCTAssertGreaterThan(leadBackTargets, 0)
    }
}
