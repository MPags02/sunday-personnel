import XCTest
@testable import PersonnelCore

final class UnderthrownDeepBallTests: XCTestCase {
    private func arrival(_ corner: Athlete, forward: Double, across: Double = 0, watching: Bool = true) -> FieldCatchPoint.Arrival {
        .init(defender: corner, distance: hypot(forward, across), markerTrackedBall: watching,
              position: .init(forward: forward, lateral: across, motion: 0.5))
    }

    /// The receiver and his marker play the same short ball. Only a marker behind the receiver, watching the
    /// throw, can get there first, and the receiver needs time in the air to stop.
    func testTheReceiverAndHisMarkerPlayTheSameShortBall() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let qb = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let geometry = ThrowGeometry(depthBehindLine: 7, lateralDistance: 12, airYards: 28)
        let trailing = arrival(corner, forward: -1.50), ahead = arrival(corner, forward: 1.50)
        let turned = arrival(corner, forward: -1.50, watching: false)
        var fielded = 0, disputed = 0
        for seed: UInt64 in 0..<1_000 {
            func adjust(_ marker: FieldCatchPoint.Arrival?, flight: Double = 1.6, miss: Double = 0.25) -> (short: Int, touched: Bool, atBall: FieldCatchPoint.Arrival?)? {
                FieldCatchPoint.adjustToShortThrow(geometry: geometry, flight: flight, quarterback: qb, receiver: receiver,
                                                   marker: marker, miss: miss, seed: seed)
            }
            let alone = adjust(nil), contested = adjust(trailing)
            XCTAssertEqual(alone?.short, contested?.short)
            if let alone {
                XCTAssertGreaterThan(alone.short, 0)
                XCTAssertFalse(alone.touched)
                XCTAssertNil(alone.atBall)
                fielded += 1
            }
            if let contested {
                if contested.touched { disputed += 1 }
                // After the catch the marker is measured from the ball, which is short of the route spot.
                let atBall = try XCTUnwrap(contested.atBall)
                XCTAssertGreaterThan(atBall.position.forward, trailing.position.forward)
                XCTAssertEqual(atBall.distance, hypot(atBall.position.forward, atBall.position.lateral), accuracy: 1e-9)
            }
            XCTAssertNotEqual(adjust(ahead)?.touched, true)
            XCTAssertNotEqual(adjust(turned)?.touched, true)
            // A ball that arrives before he can react, or one far off line, is not reachable.
            XCTAssertNil(adjust(trailing, flight: 0.2))
            XCTAssertNil(adjust(trailing, miss: 0.999))
        }
        XCTAssertGreaterThan(disputed, 0)
        XCTAssertGreaterThan(fielded, disputed)
        XCTAssertLessThan(fielded, 1_000)
    }

    /// A receiver who has already braked back toward the ball is nearer to it, so a trailing marker
    /// who would have beaten a receiver still running his route no longer gets there first.
    func testTheReceiversStopCountsInTheRaceToTheBall() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let behind = arrival(corner, forward: -1.0).position
        XCTAssertTrue(FieldCatchPoint.reachesBallFirst(behind, defender: corner, receiver: receiver, short: 1.2, across: 0))
        XCTAssertFalse(FieldCatchPoint.reachesBallFirst(behind, defender: corner, receiver: receiver, short: 1.2, across: 0,
                                                        receiverBack: 1.1))
    }

    /// A quicker read and a sharper stop let the receiver work back to more short balls.
    func testTheReceiversAwarenessAndTechniqueDecideHowOftenHeGetsBack() throws {
        let clubs = Career(seed: 39067).clubs
        var receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let qb = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let geometry = ThrowGeometry(depthBehindLine: 7, lateralDistance: 12, airYards: 26)
        func fielded(awareness: Double, technique: Double) -> Int {
            receiver.skills.awareness = awareness
            receiver.skills.technique = technique
            return (0..<2_000).filter {
                FieldCatchPoint.adjustToShortThrow(geometry: geometry, flight: 1.3, quarterback: qb, receiver: receiver,
                                                   marker: nil, miss: 0.30, seed: UInt64($0)) != nil
            }.count
        }
        XCTAssertGreaterThan(fielded(awareness: 90, technique: 70), fielded(awareness: 50, technique: 70))
        XCTAssertGreaterThan(fielded(awareness: 70, technique: 90), fielded(awareness: 70, technique: 50))
    }

    /// Ordinary games. An adjusted throw is an open deep route in the field, charted at the depth where it
    /// was played, filmed as a deep target, and reconciled in the box score. A drop or a knock-away comes
    /// up only about once in several hundred games, so replay the schedule with new seeds until every
    /// outcome has appeared.
    func testAnAdjustedThrowIsAnOpenDeepRouteChartedWhereItWasCaught() throws {
        let league = Career(seed: 39067)
        var position: [Int: Position] = [:]
        for club in league.clubs { for player in club.players { position[player.id] = player.position } }
        let outcomes: Set<String> = ["caught", "dropped", "knocked away"]
        var seen = Set<String>(), games = 0, round: UInt64 = 0
        search: while games < 8_000 {
            for fixture in league.schedule where games < 8_000 {
                games += 1
                var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                             seed: 39067 &* 1000 &+ UInt64(fixture.id) &+ round &* 1_000_003)
                while let play = match.advance() {
                    guard let pass = play.pass, let back = pass.cameBackYards else { continue }
                    let air = try XCTUnwrap(pass.targetAirYards)
                    let target = try XCTUnwrap(play.targetID)
                    XCTAssertGreaterThan(back, 0)
                    XCTAssertGreaterThanOrEqual(air + back, 20)
                    XCTAssertLessThan(air, 100 - play.spot)
                    XCTAssertEqual(pass.target, .downfield)
                    XCTAssertEqual(pass.targetOpen, true)
                    XCTAssertTrue([.wr, .te].contains(position[target]))
                    XCTAssertNotEqual(pass.bracket?.receiverID, target)
                    XCTAssertTrue([.caught, .incomplete, .intercepted].contains(pass.result))
                    if pass.result == .incomplete {
                        // Dropped, or knocked away by the defender who reached the catch point: his marker, or the safety.
                        XCTAssertTrue(pass.drop == true || (pass.breakupByID == (pass.catchPointDefenderID ?? play.targetDefender)
                                                            && pass.breakupContact == .ball),
                                      "\(String(describing: pass.breakupByID)) \(String(describing: pass.catchPointDefenderID)) \(String(describing: play.targetDefender)) \(String(describing: pass.drop))")
                    }
                    let film = play.film(name: { String($0) })
                    XCTAssertTrue(film.result.contains("deep target"))
                    XCTAssertTrue(film.chart.contains { $0.label == "Underthrown" && $0.value == "Receiver came back \(back) yd" })
                    let before = match.record.through(play.id), after = match.record.through(play.id + 1)
                    XCTAssertEqual(after.players, match.record.players)
                    if pass.result == .caught {
                        XCTAssertEqual((after.players[target]?.catches ?? 0) - (before.players[target]?.catches ?? 0), 1)
                        XCTAssertGreaterThanOrEqual(play.yards, air)
                        seen.insert("caught")
                    } else if pass.result == .intercepted {
                        let defender = try XCTUnwrap(pass.catchPointDefenderID)
                        XCTAssertNotEqual(defender, play.targetDefender)
                        XCTAssertEqual(play.kind, .interception)
                        XCTAssertEqual(play.defenderID, defender)
                        XCTAssertEqual((after.players[defender]?.interceptionsMade ?? 0)
                                       - (before.players[defender]?.interceptionsMade ?? 0), 1)
                        XCTAssertEqual(after.players[target]?.catches ?? 0, before.players[target]?.catches ?? 0)
                    } else { seen.insert(pass.drop == true ? "dropped" : "knocked away") }
                }
                if seen == outcomes { break search }
            }
            round += 1
        }
        print("Underthrown deep balls: \(seen.sorted()) after \(games) games")
        XCTAssertEqual(seen, outcomes, "after \(games) games")
        // Older tape has no adjustment charted and stays unknown.
        let old = PassEvidence(lookedDeep: true, target: .downfield, routeTime: 2.4, pressureTime: 3.1,
                               actionTime: 2.6, separated: true, pressured: false, result: .caught, yards: 24)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json["cameBackYards"] = nil
        XCTAssertNil(try JSONDecoder().decode(PassEvidence.self, from: JSONSerialization.data(withJSONObject: json)).cameBackYards)
    }
}
