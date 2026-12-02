import XCTest
@testable import PersonnelCore

final class MarkerBreakupTests: XCTestCase {
    /// The assigned marker can only play a catchable ball he watched while closing, and only on his side
    /// of the receiver's catch radius.
    func testTrackingAndPlacementDecideWhetherTheMarkerCanTouchTheBall() throws {
        let clubs = Career(seed: 39067).clubs
        let receiver = try XCTUnwrap(clubs[0].depth(at: .wr).first)
        let corner = try XCTUnwrap(clubs[1].depth(at: .cb).first)
        let watching = FieldCatchPoint.Arrival(defender: corner, distance: 0.85, markerTrackedBall: true)
        let turned = FieldCatchPoint.Arrival(defender: corner, distance: 0.85, markerTrackedBall: false)
        let outsideReach = FieldCatchPoint.Arrival(defender: corner, distance: 1.99, markerTrackedBall: true)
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
                guard let marker = play.targetDefender else { continue }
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
}
