import XCTest
@testable import PersonnelCore

final class MultiplePressureTests: XCTestCase {
    func testActualPocketClockExcludesLateAndDuplicateRushers() throws {
        let teams = Career(seed: 64513).clubs
        let qb = teams[0].depth(at: .qb)[0], receiver = teams[0].depth(at: .wr)[0]
        let edge = teams[1].depth(at: .edge)[0], inside = teams[1].depth(at: .dt)[0]
        let blitzer = teams[1].depth(at: .lb)[0]
        var matchup = PassMatchup(quarterback: qb, receiver: receiver, outlet: teams[0].depth(at: .rb)[0],
                                  protection: 72, rush: 70, coverage: 68, attack: .spread, shell: .press)
        matchup.rushPersonnel = (edge, inside)
        matchup.interiorRush = (70, 72)
        matchup.blitz = Blitz(rusher: blitzer, lane: .interior, blocker: nil, helperPicksUp: false, replacement: nil,
                              alignment: BlitzAlignment(width: 1.5, depth: 2.5))
        func arrivals(until time: Double) -> [RushPressure] {
            matchup.additionalPressures(first: edge.id, edge: 2.1, inside: 2.3, extra: 2.45, until: time) ?? []
        }
        let finish = SackFinish(firstID: edge.id, sharedID: blitzer.id, firstContact: 2.28, sharedContact: 2.47, securedAt: 2.53)
        let onSack = matchup.additionalPressures(first: edge.id, edge: 2.1, inside: 2.3, extra: 2.45, until: 2.28, sackFinish: finish)
        XCTAssertEqual(onSack?.map(\.rusherID), [blitzer.id])
        XCTAssertTrue(arrivals(until: 2.1).isEmpty)
        XCTAssertEqual(arrivals(until: 2.35).map(\.rusherID), [inside.id])
        XCTAssertEqual(arrivals(until: 2.45).map(\.rusherID), [inside.id, blitzer.id])
        matchup.rushPersonnel = (edge, edge)
        XCTAssertEqual(arrivals(until: 2.45).map(\.rusherID), [blitzer.id])
    }

    func testOneTeamPressureTwoPlayerCreditsOneSackChargeAndLegacySave() throws {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 89, offenseID: 1, down: 3, toGo: 8, spot: 50, kind: .sack, yards: -5)
        play.offensiveUnit = Array(10...20)
        play.defensiveUnit = Array(100...110)
        play.passerID = 10
        play.rusherID = 100
        play.defenderID = 100
        play.blockerID = 12
        play.extraBlocker = false
        play.coverage = .quarters
        var pass = PassEvidence(lookedDeep: false, target: nil, routeTime: 2.8, pressureTime: 2.1,
                                actionTime: 2.45, separated: false, pressured: true, result: .sacked, yards: -5)
        pass.rushLane = .edge
        pass.sackTiming = .beforeFirstRelease
        pass.otherRush = RushAssignment(blockerID: 13, rusherID: 101)
        pass.additionalPressures = [.init(rusherID: 101, arrival: 2.3), .init(rusherID: 999, arrival: 2.2)]
        play.pass = pass
        var game = GameRecord(homeID: 1, awayID: 2)
        game.chartsSackProtection = true
        game.chartsMultiplePressures = true
        game.append(play)
        XCTAssertEqual(game.players[10]?.film?.pressuredDropbacks, 1)
        XCTAssertEqual(game.players[100]?.pressures, 1)
        XCTAssertEqual(game.players[100]?.firstPressures, 1)
        XCTAssertEqual(game.players[101]?.pressures, 1)
        XCTAssertEqual(game.players[101]?.firstPressures, 0)
        XCTAssertNil(game.players[999])
        XCTAssertEqual(game.players[12]?.film?.pressuresAllowed, 1)
        XCTAssertEqual(game.players[13]?.film?.pressuresAllowed, 1)
        XCTAssertEqual(game.players[13]?.film?.firstPressuresAllowed, 0)
        XCTAssertEqual(game.players[12]?.sacksAllowed, 1)
        XCTAssertEqual(game.players[13]?.sacksAllowed, 0)
        XCTAssertEqual(play.sackAllowedBy, 12)
        XCTAssertEqual(play.additionalPressureParticipants.map(\.rusherID), [101])
        let film = play.film(name: String.init)
        XCTAssertTrue(film.credits.contains(FilmFact(label: "Pressure", value: "100")))
        XCTAssertTrue(film.chart.contains(FilmFact(label: "Also pressured", value: "101")))
        pass.additionalPressures = nil
        play.pass = pass
        var historical = GameRecord(homeID: 1, awayID: 2)
        historical.append(play)
        let old = try PropertyListDecoder().decode(GameRecord.self, from: PropertyListEncoder().encode(historical))
        XCTAssertNil(old.chartsMultiplePressures)
        XCTAssertEqual(old.players[101]?.pressures, 0)
        XCTAssertEqual(old.players[100]?.firstPressures, 1)
        var career = try XCTUnwrap(old.players[101])
        career.add(try XCTUnwrap(game.players[101]))
        XCTAssertEqual(career.pressures, 1)
        XCTAssertEqual(career.firstPressures, 0)
        XCTAssertEqual(career.film?.rushPressureSample?.rushes, 1)
        XCTAssertEqual(career.film?.rushOpportunities, 2)
    }
}
