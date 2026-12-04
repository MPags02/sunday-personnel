import XCTest
@testable import PersonnelCore

final class DefensivePassInterferenceTests: XCTestCase {
    func testOnlyReachableReceiverContactCanDrawTheFlag() throws {
        let clubs = Career(seed: 64511).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let safety = try XCTUnwrap(clubs[1].depth(at: .s).first)

        func arrival(distance: Double, tracked: Bool) -> FieldCatchPoint.Arrival {
            .init(defender: safety, distance: distance, markerTrackedBall: tracked,
                  position: .init(forward: -distance, lateral: 0, motion: 0))
        }

        func flag(_ depth: Int = 28, arrival: FieldCatchPoint.Arrival? = nil,
                  contactedBy: Athlete? = nil, reachable: Bool = true, playedBall: Bool = false, draw: Double = 0)
            -> DefensivePassInterference? {
            DefensivePassInterference.atCatchPoint(receiver: receiver, arrival: arrival,
                receiverContact: contactedBy, airYards: depth, flight: 1.2, reachable: reachable,
                playedBallFirst: playedBall, draw: draw)
        }

        XCTAssertNil(flag())
        XCTAssertNil(flag(arrival: arrival(distance: 1.5, tracked: false)))
        XCTAssertNil(flag(1, contactedBy: corner))
        XCTAssertNil(flag(arrival: arrival(distance: 0.15, tracked: false), reachable: false))
        XCTAssertNil(flag(arrival: arrival(distance: 0.15, tracked: true), playedBall: true))
        let helpingFoul = try XCTUnwrap(flag(arrival: arrival(distance: 0.15, tracked: false)))
        XCTAssertEqual(helpingFoul.defenderID, safety.id)
        XCTAssertEqual(helpingFoul.receiverID, receiver.id)
        XCTAssertEqual(helpingFoul.enforcedYards(from: 45), 28)
        XCTAssertEqual(helpingFoul.enforcedYards(from: 90), 9)
        XCTAssertEqual(helpingFoul.enforcedYards(from: 99), 0)

        let knownContact = try XCTUnwrap(flag(7, arrival: arrival(distance: 1.5, tracked: false), contactedBy: corner))
        XCTAssertEqual(knownContact.defenderID, corner.id)
        XCTAssertEqual(knownContact.enforcedYards(from: 45), 7)

        func flags(distance: Double, tracked: Bool) -> Int {
            (0..<64).filter { n in
                flag(arrival: arrival(distance: distance, tracked: tracked), draw: Double(n) / 64) != nil
            }.count
        }
        XCTAssertGreaterThan(flags(distance: 0.2, tracked: false), flags(distance: 0.9, tracked: false))
        XCTAssertGreaterThan(flags(distance: 0.2, tracked: false), flags(distance: 0.2, tracked: true))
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
