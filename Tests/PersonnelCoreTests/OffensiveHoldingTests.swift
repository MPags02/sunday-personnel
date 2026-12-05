import XCTest
@testable import PersonnelCore

final class OffensiveHoldingTests: XCTestCase {
    func testFrontSideCanBeInsideOrOutsideButOptionGiveNeverBlocksTheReadEnd() throws {
        let clubs = Career(seed: 71318).clubs
        let offense = try AvailableRoster(clubs[6]), defense = try AvailableRoster(clubs[8])
        for left in [false, true] {
            let group = Formation(attackers: offense, defenders: defense, nickel: true, heavy: false,
                targetDraw: 0.31, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
            var outside = 0, inside = 0, withoutRunnerContact = 0
            for optionGive in [false, true] {
                for seed in 1...160 {
                    var draw = RandomSource(seed: UInt64(seed))
                    let read = RunRead(space: 0.6, zone: true, back: group.back, draw: 0.36)
                    let approach = HandoffApproach(in: group, zone: true, optionGive: optionGive,
                        underCenter: false, tired: 0, random: &draw)
                    var threat: RushAssignment?
                    let contact = RunFrontContact(in: group, zone: true, optionGive: optionGive,
                        approach: approach, read: read, earlyRead: nil, onFirstThreat: { blocker, defender in
                            threat = RushAssignment(blockerID: blocker.id, rusherID: defender.id)
                        }, random: &draw)
                    let assignment = try XCTUnwrap(threat)
                    if optionGive {
                        XCTAssertNotEqual(assignment.rusherID, group.edge.id)
                    } else if assignment.rusherID == group.edge.id {
                        XCTAssertEqual(assignment.blockerID, group.tackle.id)
                        outside += 1
                    } else {
                        inside += 1
                    }
                    if let contact {
                        XCTAssertEqual(assignment.blockerID, contact.blocker.id)
                        XCTAssertEqual(assignment.rusherID, contact.defender.id)
                    } else {
                        withoutRunnerContact += 1
                    }
                }
            }
            XCTAssertGreaterThan(outside, 0)
            XCTAssertGreaterThan(inside, 0)
            XCTAssertGreaterThan(withoutRunnerContact, 0)
        }
    }

    func testNamedFlagsReferencePlayersOnOppositeUnitsAndSurviveFilmAndReload() throws {
        let clubs = Career(seed: 310967).clubs
        var roles = Set<String>(), interior = 0, edge = 0, perimeter = 0, help = 0
        // Search games until every kind of offender has been flagged; a single fixed sample can miss a rare one.
        for seed in 8800..<10800 where !(interior > 0 && edge > 0 && perimeter > 0 && help > 0) || seed < 8928 {
            let home = clubs[seed % clubs.count], away = clubs[(seed + 13) % clubs.count]
            let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed))
            for snap in game.finish().events {
                guard let call = snap.offensiveHolding, let block = call.block else { continue }
                let offender = try XCTUnwrap(people[block.blockerID])
                let opponent = try XCTUnwrap(people[block.defenderID])
                XCTAssertTrue(snap.offensiveUnit.contains(offender.id))
                XCTAssertTrue(snap.defensiveUnit.contains(opponent.id))
                XCTAssertNotEqual(snap.carrierID, offender.id)
                XCTAssertTrue(snap.detail.contains(offender.name))
                roles.insert(block.duty)
                if [.og, .c].contains(offender.position) { interior += 1 }
                if offender.position == .ot { edge += 1 }
                if offender.position == .wr { perimeter += 1 }
                if [.te, .rb].contains(offender.position) { help += 1 }
                let film = snap.film(name: { people[$0]?.name ?? "unknown" })
                let label = snap.kind == .offensivePenalty ? "Holding block" : "Penalty declined"
                let row = try XCTUnwrap(film.chart.first { $0.label == label })
                XCTAssertTrue(row.value.contains(offender.name))
                XCTAssertTrue(row.value.contains(opponent.name))
                XCTAssertEqual(snap.declinedHoldingOn, snap.kind == .offensivePenalty ? nil : offender.id)
                let data = try JSONEncoder().encode(snap)
                XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: data), snap)
            }
        }
        XCTAssertGreaterThan(interior, 0)
        XCTAssertGreaterThan(edge, 0)
        XCTAssertGreaterThan(perimeter, 0)
        XCTAssertGreaterThan(help, 0)
        XCTAssertTrue(roles.contains("Entry block"))
        XCTAssertTrue(roles.contains("Front-side block"))
        XCTAssertTrue(roles.contains("Pass protection"))
    }

    func testHelperMustEngageAndFreeRusherCannotSupplyACulprit() throws {
        let clubs = Career(seed: 53253).clubs
        var game = try FootballGame(home: clubs[2], away: clubs[10], seed: 79121)
        var play = try XCTUnwrap(game.finish().events.first { $0.pass != nil && $0.blockerID != nil })
        var pass = try XCTUnwrap(play.pass)
        let blocker = try XCTUnwrap(play.blockerID), rusher = try XCTUnwrap(play.rusherID)
        pass.otherRush = nil
        pass.oppositeEdge = nil
        pass.oppositeInterior = nil
        pass.screenBlock = nil
        pass.blitz = nil
        pass.pickup = ProtectionPickup(playerID: blocker, madeContact: false, boughtRelease: false,
                                       expectedContact: 50, opponentID: rusher)
        play.pass = pass
        XCTAssertNil(OffensiveHolding(on: play, frontRunBlock: nil, draw: 0.5).block)

        play.blockerID = nil
        pass.pickup = nil
        play.pass = pass
        XCTAssertNil(OffensiveHolding(on: play, frontRunBlock: nil, draw: 0.5).block)
        pass.pickup = ProtectionPickup(playerID: blocker, madeContact: true, boughtRelease: false,
                                       expectedContact: 50, opponentID: rusher)
        play.pass = pass
        let help = try XCTUnwrap(OffensiveHolding(on: play, frontRunBlock: nil, draw: 0.5).block)
        XCTAssertEqual(help.blockerID, blocker)
        XCTAssertEqual(help.defenderID, rusher)
        XCTAssertEqual(help.duty, "Protection help")
    }

    func testHoldingWeightsTheDecisiveRusherAndKeepsTheOtherInteriorDuelEligible() throws {
        let clubs = Career(seed: 53253).clubs
        var game = try FootballGame(home: clubs[2], away: clubs[10], seed: 79121)
        var play = try XCTUnwrap(game.finish().events.first {
            $0.blockerID != nil && $0.rusherID != nil && $0.pass?.oppositeInterior != nil
        })
        var pass = try XCTUnwrap(play.pass)
        let first = try XCTUnwrap(play.rusherID)
        let otherInterior = try XCTUnwrap(pass.oppositeInterior)
        pass.otherRush = nil
        pass.oppositeEdge = nil
        pass.screenBlock = nil
        pass.pickup = nil
        pass.blitz = nil
        pass.forcedPressure = true
        pass.proximity = ProximityPressure(time: 0, lane: .interior, rusherID: otherInterior.rusherID)
        play.pass = pass

        let current = try XCTUnwrap(OffensiveHolding(on: play, frontRunBlock: nil, draw: 0.55).block)
        XCTAssertEqual(current.defenderID, first)

        pass.forcedPressure = nil
        play.pass = pass
        let older = try XCTUnwrap(OffensiveHolding(on: play, frontRunBlock: nil, draw: 0.55).block)
        XCTAssertEqual(older.blockerID, otherInterior.blockerID)
        XCTAssertEqual(older.defenderID, otherInterior.rusherID)
    }

    func testUnknownEngagementAndLegacyPenaltyKeepTheirActualInformation() throws {
        var play = PlayEvent(id: 18, quarter: 2, seconds: 78, offenseID: 1, down: 4,
                             toGo: 3, spot: 39, kind: .run, yards: 1)
        let newCall = OffensiveHolding(on: play, frontRunBlock: nil, draw: 0.3)
        XCTAssertNil(newCall.block)
        play.offensiveHolding = newCall
        XCTAssertEqual(play.film(name: String.init).chart.first { $0.label == "Penalty declined" }?.value,
                       "Offensive holding")
        play.offensiveHolding = nil
        play.declinedHoldingOn = 81
        let data = try JSONEncoder().encode(play)
        let older = try JSONDecoder().decode(PlayEvent.self, from: data)
        XCTAssertNil(older.offensiveHolding)
        XCTAssertEqual(older.film(name: String.init).chart.first { $0.label == "Penalty declined" }?.value,
                       "Offensive holding · 81")
    }
}
