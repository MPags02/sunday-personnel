import XCTest
@testable import PersonnelCore

final class MarkerBreakupTests: XCTestCase {
    private func arrival(_ corner: Athlete, forward: Double, across: Double = 0, watching: Bool = true) -> FieldCatchPoint.Arrival {
        .init(defender: corner, distance: hypot(forward, across), markerTrackedBall: watching,
              position: .init(forward: forward, lateral: across, motion: 0.5))
    }

    /// The assigned marker can only play a catchable ball he watched while closing, and only on his side
    /// of the receiver's catch radius.
    func testTrackingAndPlacementDecideWhetherTheMarkerCanTouchTheBall() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let watching = arrival(corner, forward: -0.85)
        let turned = arrival(corner, forward: -0.85, watching: false)
        let outsideReach = arrival(corner, forward: -1.99)
        var touched = 0
        for seed: UInt64 in 0..<500 {
            if FieldCatchPoint.recoversToBall(watching, receiver: receiver, placement: 0.8, seed: seed) { touched += 1 }
            XCTAssertFalse(FieldCatchPoint.recoversToBall(turned, receiver: receiver, placement: 0.8, seed: seed))
            XCTAssertFalse(FieldCatchPoint.recoversToBall(outsideReach, receiver: receiver, placement: 0.8, seed: seed))
            // A ball delivered into the receiver's hands is never on the marker's side.
            XCTAssertFalse(FieldCatchPoint.recoversToBall(watching, receiver: receiver, placement: 0, seed: seed))
        }
        XCTAssertGreaterThan(touched, 0)
        XCTAssertLessThan(touched, 500)
    }

    /// The contest reads where the marker is beside the route: behind the receiver he can reach a short
    /// ball, in front of him a long one, and only on his own side.
    func testTheMarkersPositionDecidesWhichMissesHeCanReach() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        func touches(_ location: FieldCatchPoint.Arrival, short: Double, across: Double) -> Bool {
            FieldCatchPoint.reachesBallFirst(location.position, defender: corner, receiver: receiver, short: short, across: across)
        }
        let behind = arrival(corner, forward: -1.4), ahead = arrival(corner, forward: 1.4)
        let alongside = arrival(corner, forward: 0, across: 1.4)
        XCTAssertTrue(touches(behind, short: 1.1, across: 0))
        XCTAssertFalse(touches(ahead, short: 1.1, across: 0))
        XCTAssertTrue(touches(ahead, short: -1.1, across: 0))
        XCTAssertFalse(touches(behind, short: -1.1, across: 0))
        XCTAssertTrue(touches(alongside, short: 0, across: 1.1))
        XCTAssertFalse(touches(alongside, short: 0, across: -1.1))
        // The same miss in the same game, one marker trailing and one in front: the breakups never coincide.
        var trailing = 0, inFront = 0
        for seed: UInt64 in 0..<2_000 {
            let back = FieldCatchPoint.recoversToBall(arrival(corner, forward: -0.85), receiver: receiver, placement: 0.9, seed: seed)
            let front = FieldCatchPoint.recoversToBall(arrival(corner, forward: 0.85), receiver: receiver, placement: 0.9, seed: seed)
            XCTAssertFalse(back && front)
            let ball = FieldCatchPoint.ballOffset(placement: 0.9, seed: seed)
            if back { trailing += 1; XCTAssertGreaterThan(ball.short, 0) }
            if front { inFront += 1; XCTAssertLessThan(ball.short, 0) }
        }
        XCTAssertGreaterThan(trailing, 0)
        XCTAssertGreaterThan(inFront, 0)
    }

    /// Ordinary games. A marker who reached an open read can knock away a catchable ball without an
    /// interception chance; nobody is credited when no defender reached the receiver.
    func testAMarkerWhoReachedAnOpenReadCanBreakUpACatchableBall() throws {
        let league = Career(seed: 39067)
        var seen = Set<String>()
        for fixture in league.schedule.prefix(80) {
            var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                         seed: 39067 &* 1000 &+ UInt64(fixture.id))
            while let play = match.advance() {
                guard let pass = play.pass, play.targetID != nil, pass.target != .outlet, pass.targetOpen == true,
                      [.caught, .incomplete, .intercepted].contains(pass.result) else { continue }
                if pass.drop == true { XCTAssertNil(pass.breakupByID) }
                // A ball batted at the line never reaches the receiver or his marker (#126).
                guard pass.lineDeflection == nil, let marker = play.targetDefender else { continue }
                if pass.catchPointDefenderID == nil {
                    // A receiver open on the read whom no defender reached is never broken up.
                    XCTAssertNil(pass.breakupByID)
                    if pass.result == .caught { seen.insert("open and caught") }
                    continue
                }
                guard pass.catchPointDefenderID == marker, pass.bracket == nil, pass.result == .incomplete,
                      pass.breakupByID == marker, pass.interceptionAttemptID == nil else { continue }
                XCTAssertNotEqual(pass.drop, true)
                XCTAssertEqual(pass.breakupContact, .ball)
                let before = match.record.through(play.id), after = match.record.through(play.id + 1)
                XCTAssertEqual(after.players, match.record.players)
                let gained = (after.players[marker]?.passBreakups ?? 0) - (before.players[marker]?.passBreakups ?? 0)
                XCTAssertEqual(gained, 1)
                let film = play.film(name: { String($0) })
                XCTAssertTrue(film.credits.contains { $0.label == "Breakup" && $0.value == String(marker) })
                XCTAssertTrue(film.result.hasPrefix("Pass broken up"))
                seen.insert("marker breakup")
            }
            if seen.count == 2 { break }
        }
        XCTAssertEqual(seen, ["open and caught", "marker breakup"])
    }

    func testAChartedDefendersHitCreditsTheCatchHeDislodges() throws {
        let clubs = Career(seed: 39067).clubs
        var receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        var quarterback = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let outlet = try XCTUnwrap(clubs[0].depth(at: .rb).first)
        var corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        var safety = try XCTUnwrap(clubs[1].depth(at: .s).first)
        let linebacker = try XCTUnwrap(clubs[1].depth(at: .lb).first)
        receiver.skills.hands = 53
        quarterback.style.vertical = 1
        quarterback.style.risk = 1
        quarterback.skills.technique = 95
        corner.skills.power = 60
        safety.skills.power = 60
        corner.skills.technique = 78
        safety.skills.technique = 78
        corner.skills.awareness = 74
        safety.skills.awareness = 74

        var light = PassMatchup(quarterback: quarterback, receiver: receiver, outlet: outlet,
                                protection: 95, rush: 42, coverage: 78, attack: .spread, shell: .press, holdsOutlet: false)
        light.conversionDistance = 16
        light.duties = CoverageDuties(short: corner, deep: safety, outlet: linebacker)
        var hard = light
        hard.duties?.short.skills.power = 99
        hard.duties?.deep.skills.power = 99

        var trueDrops = 0, dislodged = 0
        for seed in UInt64(0)..<16_384 where trueDrops == 0 || dislodged == 0 {
            let noHardHit = Passing.resolve(light, seed: seed)
            let hardHit = Passing.resolve(hard, seed: seed)
            guard hardHit.targetOpen == false, hardHit.result == .incomplete, hardHit.catchable == true,
                  let atBall = hardHit.catchPointDefenderID else { continue }
            XCTAssertEqual(noHardHit.catchPointDefenderID, atBall)
            XCTAssertEqual(noHardHit.target, hardHit.target)
            XCTAssertEqual(noHardHit.targetAirYards, hardHit.targetAirYards)
            XCTAssertEqual(noHardHit.actionTime, hardHit.actionTime)
            if noHardHit.result == .caught {
                XCTAssertEqual(hardHit.breakupByID, atBall)
                XCTAssertEqual(hardHit.breakupContact, .receiver)
                XCTAssertNotEqual(hardHit.drop, true)
                dislodged += 1
            } else if noHardHit.drop == true && hardHit.drop == true {
                XCTAssertNil(hardHit.breakupByID)
                XCTAssertNil(hardHit.breakupContact)
                trueDrops += 1
            }
        }
        XCTAssertGreaterThan(trueDrops, 0)
        XCTAssertGreaterThan(dislodged, 0)
    }
}
