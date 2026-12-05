import XCTest
@testable import PersonnelCore

final class DefensivePassInterferenceTests: XCTestCase {
    func testEarlyContactThroughTheReceiverDiffersFromAReachToTheBall() throws {
        let clubs = Career(seed: 64511).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let safety = try XCTUnwrap(clubs[1].depth(at: .s).first)

        func arrival(depth: Double, width: Double = 0, tracked: Bool = true) -> FieldCatchPoint.Arrival {
            .init(defender: safety, distance: hypot(depth, width), markerTrackedBall: tracked,
                  position: .init(forward: depth, lateral: width, motion: 0))
        }

        func flag(_ depth: Int = 28, marker: FieldCatchPoint.Arrival? = nil,
                  receiverPoint: FieldPoint = .init(depth: -0.45, width: 0), contactedBy: Athlete? = nil,
                  reachable: Bool = true, playedBall: Bool = false, draw: Double = 0) -> DefensivePassInterference? {
            DefensivePassInterference.atCatchPoint(receiver: receiver, defendersFromBall: marker.map { [$0] } ?? [],
                receiverFromBall: receiverPoint, receiverContact: contactedBy, airYards: depth, flight: 1.2,
                reachable: reachable, ballPlayedBy: playedBall ? marker?.defender.id : nil, draw: draw)
        }

        let through = arrival(depth: -1.35)
        let around = arrival(depth: -1.35, width: 1.45)
        XCTAssertNil(flag())
        XCTAssertNil(flag(marker: around, playedBall: true))
        XCTAssertNil(flag(marker: through, receiverPoint: .init(depth: 0.65, width: 0), playedBall: true))
        XCTAssertNil(flag(1, contactedBy: corner))
        XCTAssertNil(flag(marker: through, reachable: false))
        let helpingFoul = try XCTUnwrap(flag(marker: through, playedBall: true))
        XCTAssertEqual(helpingFoul.defenderID, safety.id)
        XCTAssertEqual(helpingFoul.receiverID, receiver.id)
        XCTAssertEqual(helpingFoul.enforcedYards(from: 45), 28)
        XCTAssertEqual(helpingFoul.enforcedYards(from: 90), 9)
        XCTAssertEqual(helpingFoul.enforcedYards(from: 99), 0)

        let knownContact = try XCTUnwrap(flag(7, marker: around, contactedBy: corner))
        XCTAssertEqual(knownContact.defenderID, corner.id)
        XCTAssertEqual(knownContact.enforcedYards(from: 45), 7)
        XCTAssertNil(flag(marker: through, draw: 1))
    }

    func testTheSafetyPlayingTheBallDoesNotHideTheCornersRestriction() throws {
        let clubs = Career(seed: 64511).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let safety = try XCTUnwrap(clubs[1].depth(at: .s).first)
        let clean = FieldCatchPoint.Arrival(defender: safety, distance: 0.5, markerTrackedBall: true,
            position: .init(forward: 0, lateral: 0.5, motion: 0))
        let restriction = FieldCatchPoint.Arrival(defender: corner, distance: 1.3, markerTrackedBall: false,
            position: .init(forward: -1.3, lateral: 0, motion: 0))

        let flag = DefensivePassInterference.atCatchPoint(receiver: receiver, defendersFromBall: [clean, restriction],
            receiverFromBall: FieldPoint(depth: -0.45, width: 0), receiverContact: nil, airYards: 28, flight: 1.2,
            reachable: true, ballPlayedBy: safety.id, draw: 0)
        XCTAssertEqual(flag?.defenderID, corner.id)
        XCTAssertEqual(flag?.airYards, 28)
    }

    func testRestrictionInFlightCanEndBeforeTheBallReachesTheReceiver() throws {
        let clubs = Career(seed: 64511).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let defender = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let trailing = FieldPoint(depth: -0.45, width: 0.40)
        let free = FieldPoint(depth: -1.1, width: 1.5)
        let sustained = DefensivePassInterference.FlightContact(defender: defender, start: trailing, finish: free, watchesBall: false)
        let alongside = DefensivePassInterference.FlightContact(defender: defender, start: free, finish: free, watchesBall: false)
        let flag = DefensivePassInterference.atCatchPoint(receiver: receiver, defendersFromBall: [],
            receiverFromBall: FieldPoint(depth: 0, width: 0), receiverContact: nil,
            airYards: 28, flight: 1.4, reachable: true, ballPlayedBy: nil, draw: 0, flightContact: sustained)
        XCTAssertEqual(flag?.defenderID, defender.id)
        XCTAssertEqual(flag?.restrictedDuringFlight, true)
        XCTAssertEqual(alongside.restriction(over: 1.4), 0)
        XCTAssertEqual(sustained.restriction(over: 0.14), 0)
    }

    func testABallTrackingMarkerCanRestrictTheReceiverFromBehind() throws {
        let clubs = Career(seed: 64511).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let defender = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let clear = FieldPoint(depth: -1.65, width: 0.20)
        let throughBack = FieldPoint(depth: -0.35, width: 0.20)
        let toTheSide = FieldPoint(depth: -0.35, width: 0.54)
        let brushesAtArrival = FieldPoint(depth: -0.76, width: 0.20)

        func flag(endingAt finish: FieldPoint, reachable: Bool = true) -> DefensivePassInterference? {
            let contact = DefensivePassInterference.FlightContact(
                defender: defender, start: clear, finish: finish, watchesBall: true)
            return DefensivePassInterference.atCatchPoint(receiver: receiver, defendersFromBall: [],
                receiverFromBall: FieldPoint(depth: 0, width: 0), receiverContact: nil, airYards: 28, flight: 1.2,
                reachable: reachable, ballPlayedBy: defender.id, draw: 0, flightContact: contact)
        }

        let restriction = try XCTUnwrap(flag(endingAt: throughBack))
        XCTAssertEqual(restriction.defenderID, defender.id)
        XCTAssertEqual(restriction.restrictedDuringFlight, true)
        XCTAssertNil(flag(endingAt: toTheSide))
        XCTAssertNil(flag(endingAt: brushesAtArrival))
        XCTAssertNil(flag(endingAt: throughBack, reachable: false))
    }

    func testAcceptedFlagsAwardFirstDownAndKeepTheCatchPointInGameFilm() throws {
        let clubs = Career(seed: 64511).clubs
        var accepted = 0
        var yards = 0
        let gameCount = 48
        for index in 0..<gameCount {
            let home = clubs[index % clubs.count]
            let away = clubs[(index + 13) % clubs.count]
            var match = try FootballGame(home: home, away: away, seed: 98_700 + UInt64(index))
            for snap in match.finish().events {
                guard let call = snap.defensivePassInterference else { continue }
                XCTAssertTrue(snap.defensiveUnit.contains(call.defenderID))
                XCTAssertTrue(snap.offensiveUnit.contains(call.receiverID))
                let film = snap.film { String($0) }
                if snap.kind == .defensivePenalty {
                    accepted += 1
                    yards += snap.yards
                    XCTAssertTrue(snap.firstDown)
                    XCTAssertEqual(snap.yards, min(call.airYards, 99 - snap.spot))
                    XCTAssertNil(snap.pass)
                    XCTAssertNil(snap.passerID)
                    XCTAssertNil(snap.tackle)
                    XCTAssertTrue(film.chart.contains { $0.label == "Catch-point foul" && $0.value.contains(String(call.defenderID)) })
                    XCTAssertTrue(film.chart.contains { $0.label == "First down at" })
                    if accepted == 1 {
                        let bytes = try PropertyListEncoder().encode(snap)
                        XCTAssertEqual(try PropertyListDecoder().decode(PlayEvent.self, from: bytes), snap)
                        var legacy = snap
                        legacy.defensivePassInterference = nil
                        let old = try PropertyListEncoder().encode(legacy)
                        XCTAssertNil(try PropertyListDecoder().decode(PlayEvent.self, from: old).defensivePassInterference)
                    }
                } else {
                    XCTAssertEqual(snap.kind, .completion)
                    XCTAssertTrue(film.chart.contains { $0.label == "Penalty declined" })
                }
            }
        }
        XCTAssertGreaterThan(accepted, 0)
        print("DPI smoke: \(accepted) accepted flags, \(yards) yards and \(accepted) automatic first downs in \(gameCount * 2) team-games.")
    }
}
