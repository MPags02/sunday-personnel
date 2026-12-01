import XCTest
@testable import PersonnelCore

final class OffensiveHoldingTests: XCTestCase {
    func testNamedFlagsReferencePlayersOnOppositeUnitsAndSurviveFilmAndReload() throws {
        let clubs = Career(seed: 310967).clubs
        var roles = Set<String>(), interior = 0, edge = 0, perimeter = 0, help = 0
        for seed in 8800..<8928 {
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
        XCTAssertTrue(roles.contains("Interior combination"))
        XCTAssertTrue(roles.contains("Pass protection"))
    }

    func testHelperMustEngageAndFreeRusherCannotSupplyACulprit() throws {
        let clubs = Career(seed: 53253).clubs
        var game = try FootballGame(home: clubs[2], away: clubs[10], seed: 79121)
        var play = try XCTUnwrap(game.finish().events.first { $0.pass != nil && $0.blockerID != nil })
        var pass = try XCTUnwrap(play.pass)
        let blocker = try XCTUnwrap(play.blockerID), rusher = try XCTUnwrap(play.rusherID)
        pass.otherRush = nil
        pass.screenBlock = nil
        pass.blitz = nil
        pass.pickup = ProtectionPickup(playerID: blocker, madeContact: false, boughtRelease: false,
                                       expectedContact: 50, opponentID: rusher)
        play.pass = pass
        XCTAssertNil(OffensiveHolding(on: play, interiorRunBlock: nil, draw: 0.5).block)

        play.blockerID = nil
        pass.pickup = nil
        play.pass = pass
        XCTAssertNil(OffensiveHolding(on: play, interiorRunBlock: nil, draw: 0.5).block)
        pass.pickup = ProtectionPickup(playerID: blocker, madeContact: true, boughtRelease: false,
                                       expectedContact: 50, opponentID: rusher)
        play.pass = pass
        let help = try XCTUnwrap(OffensiveHolding(on: play, interiorRunBlock: nil, draw: 0.5).block)
        XCTAssertEqual(help.blockerID, blocker)
        XCTAssertEqual(help.defenderID, rusher)
        XCTAssertEqual(help.duty, "Protection help")
    }

    func testUnknownEngagementAndLegacyPenaltyKeepTheirActualInformation() throws {
        var play = PlayEvent(id: 18, quarter: 2, seconds: 78, offenseID: 1, down: 4,
                             toGo: 3, spot: 39, kind: .run, yards: 1)
        let newCall = OffensiveHolding(on: play, interiorRunBlock: nil, draw: 0.3)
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
