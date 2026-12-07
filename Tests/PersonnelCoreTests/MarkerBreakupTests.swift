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

    func testOffTargetCreditUsesTheMissAtTheActualStadium() throws {
        let clubs = Career(seed: 39_067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let quarterback = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let geometry = ThrowGeometry(depthBehindLine: 8, lateralDistance: 20, airYards: 52)
        let seed: UInt64 = 134
        let miss = 0.99
        let inside = StadiumRoof.dome.throwScatter
        let outside = StadiumRoof.openAir.throwScatter
        let indoorBall = FieldCatchPoint.offTargetBall(geometry: geometry, quarterback: quarterback,
                                                     miss: miss, elements: inside, seed: seed)
        let outdoorBall = FieldCatchPoint.offTargetBall(geometry: geometry, quarterback: quarterback,
                                                      miss: miss, elements: outside, seed: seed)
        let marker = arrival(corner, forward: -indoorBall.back, across: indoorBall.across)
        let separation = hypot(outdoorBall.back - indoorBall.back, outdoorBall.across - indoorBall.across)

        XCTAssertGreaterThan(separation, FieldCatchPoint.handReach(of: corner, against: receiver))
        XCTAssertTrue(FieldCatchPoint.recoversOffTargetThrow(marker, receiver: receiver, geometry: geometry,
                                                             quarterback: quarterback, miss: miss, elements: inside, seed: seed))
        XCTAssertFalse(FieldCatchPoint.recoversOffTargetThrow(marker, receiver: receiver, geometry: geometry,
                                                              quarterback: quarterback, miss: miss, elements: outside, seed: seed))
    }

    func testAnOffTargetThrowOnlyCreditsAMarkerWhoTrackedAndReachedIt() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let quarterback = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        let geometry = ThrowGeometry(depthBehindLine: 7, lateralDistance: 10, airYards: 16)
        let trailing = arrival(corner, forward: -1.35)
        let ahead = arrival(corner, forward: 1.35)
        let turned = arrival(corner, forward: -1.35, watching: false)

        func reaches(_ marker: FieldCatchPoint.Arrival, miss: Double = 0.15, seed: UInt64) -> Bool {
            FieldCatchPoint.recoversOffTargetThrow(marker, receiver: receiver, geometry: geometry,
                                                   quarterback: quarterback, miss: miss, seed: seed)
        }

        // These two draws place the miss almost straight behind and ahead of the route.
        XCTAssertTrue(reaches(trailing, seed: 134))
        XCTAssertFalse(reaches(ahead, seed: 134))
        XCTAssertFalse(reaches(turned, seed: 134))
        XCTAssertTrue(reaches(ahead, seed: 38))
        XCTAssertFalse(reaches(trailing, seed: 38))
        XCTAssertFalse(reaches(trailing, miss: 0.98, seed: 134))
    }

    func testOnlyAFreeZoneDefenderWhoReachesTheMissCanEarnTheBreakup() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let linebacker = try XCTUnwrap(clubs[1].depth(at: .lb).first)
        let geometry = ThrowGeometry(depthBehindLine: 7, lateralDistance: 6, airYards: 8)
        let miss = (back: 1.2, across: 0.6)
        let atBall = ReceptionPursuer(defender: linebacker, width: -6.6, depth: 6.8)
        let acrossField = ReceptionPursuer(defender: linebacker, width: 6.6, depth: 6.8)
        var stillAssigned = atBall
        stillAssigned.since = 0.7
        var engagedBeforeArrival = atBall
        engagedBeforeArrival.until = 0.3
        func responder(_ zones: [ReceptionPursuer], carrying: [ReceptionPursuer] = []) -> Int? {
            let help = ReceptionHelpAssignments(pursuers: zones, leftReceivers: [receiver.id], backID: -1, carrying: carrying)
            return help.defenderAtOffTargetBall(receiver: receiver, geometry: geometry, flight: 0.7,
                                               miss: miss, yardsToGoal: 42, seed: 378)
        }
        XCTAssertEqual(responder([atBall]), linebacker.id)
        XCTAssertNil(responder([acrossField]))
        XCTAssertNil(responder([stillAssigned]))
        XCTAssertNil(responder([engagedBeforeArrival]))
        XCTAssertNil(responder([], carrying: [atBall]))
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
                    // A marker who never reached the receiver cannot earn that catch-point credit.
                    // A free zone defender can still play an inaccurate throw away from the route.
                    XCTAssertNotEqual(pass.breakupByID, marker)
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

    func testDislodgedCatchesCreditTheArrivingDefenderAndKeepGenuineDropsSeparate() throws {
        var sawDrop = false
        var sawBreakup = false
        schedules: for seasonSeed in [39_067, 64_513] as [UInt64] {
            let league = Career(seed: seasonSeed)
            for fixture in league.schedule {
                var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                             seed: seasonSeed * 1_000 + UInt64(fixture.id))
                while let play = match.advance() {
                    guard play.kind == .incompletion, let pass = play.pass, pass.catchable == true else { continue }
                    if pass.drop == true {
                        XCTAssertNil(pass.breakupByID)
                        XCTAssertNil(pass.breakupContact)
                        sawDrop = true
                    } else if pass.breakupContact == .receiver {
                        let defender = try XCTUnwrap(pass.breakupByID)
                        let receiver = try XCTUnwrap(play.targetID)
                        XCTAssertEqual(pass.targetOpen, false)
                        XCTAssertEqual(defender, pass.catchPointDefenderID)
                        XCTAssertTrue(play.defensiveUnit.contains(defender))
                        let before = match.record.through(play.id).players
                        let after = match.record.players
                        XCTAssertEqual(after[defender]?.passBreakups, (before[defender]?.passBreakups ?? 0) + 1)
                        XCTAssertEqual(after[receiver]?.film?.drops ?? 0, before[receiver]?.film?.drops ?? 0)
                        let film = play.film(name: String.init)
                        XCTAssertTrue(film.result == "Pass broken up" || film.result.hasPrefix("Pass broken up · "))
                        XCTAssertTrue(film.credits.contains { $0.label == "Breakup" && $0.value == String(defender) })
                        XCTAssertTrue(play.detail.contains(" broke up the pass to "))
                        sawBreakup = true
                    }
                    if sawDrop && sawBreakup { break schedules }
                }
            }
        }
        XCTAssertTrue(sawDrop)
        XCTAssertTrue(sawBreakup)
    }
    // Diagnostic only. Compare ordinary real-drive calls to a deliberately tight match at the catch.
    func testTraceCatchContestAvailability() throws {
        let clubs = Career(seed: 39_067).clubs
        var quarterback = try XCTUnwrap(clubs[0].depth(at: .qb).first)
        var receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        var marker = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        quarterback.style.risk = 1
        quarterback.skills.technique = 95
        receiver.skills.speed = 65
        receiver.skills.hands = 70
        marker.skills.technique = 93
        marker.skills.power = 96
        for shell in [Coverage.press, .quarters] {
            for coverage: Double in [55, 70, 85] {
                var matchup = PassMatchup(quarterback: quarterback, receiver: receiver, outlet: receiver,
                                          protection: 120, rush: 40, coverage: coverage,
                                          attack: .spread, shell: shell, yardsToGoal: 67, holdsOutlet: true)
                matchup.verticalReadAdjustment = 1
                matchup.duties = CoverageDuties(short: marker, deep: marker, outlet: marker)
                var closedAtBall = 0, catchable = 0, first: UInt64?
                for seed: UInt64 in 1...8_192 {
                    let result = Passing.resolve(matchup, seed: seed)
                    guard result.targetOpen == false, result.catchPointDefenderID != nil else { continue }
                    closedAtBall += 1
                    if result.catchable == true { catchable += 1 }
                    if result.catchable == true, result.breakupContact == .receiver { first = first ?? seed }
                }
                print("PASS CONTEST shell=\(shell) coverage=\(coverage) closedAtBall=\(closedAtBall) catchable=\(catchable) dislodgedSeed=\(String(describing: first))")
            }
        }
        var closedAtBall = 0, catchable = 0
        var example: (home: Int, away: Int, seed: UInt64)?
        for number in 0..<24_000 {
            let home = number % 32, away = (number * 7 + 5) % 32
            let seed = 84_300_000 + UInt64(number)
            guard home != away else { continue }
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed,
                                        fourthQuarterSeconds: 78, homeDriveAt: 47, homeTimeouts: 1, homeDeficit: 6)
            guard let play = game.advance(), let result = play.pass,
                  result.targetOpen == false, result.catchPointDefenderID != nil else { continue }
            closedAtBall += 1
            if result.catchable == true {
                catchable += 1
                if result.breakupContact == .receiver, example == nil {
                    example = (home, away, seed)
                }
            }
        }
        print("DRIVE CONTEST closedAtBall=\(closedAtBall) catchable=\(catchable) dislodged=\(String(describing: example))")
    }

}
