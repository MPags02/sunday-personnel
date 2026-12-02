import XCTest
@testable import PersonnelCore

final class SharedMarkerPositionTests: XCTestCase {
    /// The contest for the ball, the first tackle after a catch and the start of an interception return all
    /// read one position for the receiver's marker.
    func testTheContestTheFirstTackleAndAnInterceptionShareOneMarkerPosition() throws {
        let players = Career(seed: 168817).clubs[0].players
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        var reached = 0, sides = Set<CatchLeverage>()
        for seed in UInt64(1)...600 {
            for (air, vertical, shell) in [(11, false, Coverage.quarters), (16, false, .press), (24, true, .disguise)] {
                let lead = Double(seed % 9) * 0.12 - 0.50
                let marker = FieldCatchPoint.marker(receiver: receiver, defender: corner, shell: shell, air: air,
                                                    vertical: vertical, lead: lead, seed: seed)
                let position = marker.arrival.position
                XCTAssertEqual(hypot(position.forward, position.lateral), marker.arrival.distance, accuracy: 1e-9)
                XCTAssertGreaterThanOrEqual(position.lateral, 0)
                // The catch-point contest charts the same marker in the same place.
                if let arrival = FieldCatchPoint.arrival(receiver: receiver, defender: corner, support: nil, shell: shell,
                        alignment: .outside, air: air, goal: 60, vertical: vertical, lead: lead, releaseTime: 2.4,
                        travel: 0.9, seed: seed) {
                    reached += 1
                    XCTAssertEqual(arrival.defender.id, corner.id)
                    XCTAssertEqual(arrival.distance, marker.arrival.distance)
                    XCTAssertEqual(arrival.position, position)
                }
                // The first tackle after a catch meets the receiver from that side and distance.
                let contact = RouteCatchRun.Contact(receiver: receiver, marker: marker.arrival, placement: 0.6,
                    vertical: vertical, pattern: nil, breaksAtMarker: false, air: air, lead: lead)
                XCTAssertEqual(contact.forward, position.forward)
                let side: CatchLeverage = position.forward < -0.30 ? .trailing : (position.forward > 0.30 ? .inFront : .alongside)
                XCTAssertEqual(contact.leverage, side)
                sides.insert(contact.leverage)
                // An interception by that marker starts the receiver where the same position puts him.
                let start = InterceptionStart.chart(receiver: receiver, marker: corner, shell: shell, air: air,
                    vertical: vertical, lead: lead, placement: 0.6, pattern: nil, breaksAtMarker: false, seed: seed)
                XCTAssertEqual(start.receiverForward, position.forward)
                XCTAssertEqual(start.receiverAcross, position.lateral)
                XCTAssertEqual(start.receiverPace, contact.upfieldPace)
                XCTAssertEqual(start.drove, marker.sawFlight)
            }
        }
        XCTAssertGreaterThan(reached, 0)
        XCTAssertEqual(sides, [.trailing, .inFront, .alongside])
    }

    /// A marker who knocks the ball away was on the ball's side of the route, so it can only happen where his
    /// position puts him nearer the ball than the receiver.
    func testAMarkerBreakupComesFromHisSideOfTheRoute() throws {
        let players = Career(seed: 168817).clubs[0].players
        let receiver = try XCTUnwrap(players.first { $0.position == .wr })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        var trailingShort = 0, trailingLong = 0, frontLong = 0, frontShort = 0
        for seed in UInt64(1)...4_000 {
            let lead = Double(seed % 9) * 0.12 - 0.60
            guard let arrival = FieldCatchPoint.arrival(receiver: receiver, defender: corner, support: nil, shell: .press,
                    alignment: .outside, air: 14, goal: 60, vertical: false, lead: lead, releaseTime: 2.4,
                    travel: 0.9, seed: seed), arrival.markerTrackedBall,
                  FieldCatchPoint.recoversToBall(arrival, receiver: receiver, placement: 1, seed: seed) else { continue }
            let ball = FieldCatchPoint.ballOffset(placement: 1, seed: seed)
            let toMarker = hypot(arrival.position.forward + ball.short, arrival.position.lateral - ball.across)
            XCTAssertLessThan(toMarker, hypot(ball.short, ball.across))
            if arrival.position.forward < -0.30 { if ball.short > 0 { trailingShort += 1 } else { trailingLong += 1 } }
            if arrival.position.forward > 0.30 { if ball.short < 0 { frontLong += 1 } else { frontShort += 1 } }
        }
        // A marker mostly beside the receiver can still reach across; one squarely behind or in front cannot.
        XCTAssertGreaterThan(trailingShort, trailingLong * 3)
        XCTAssertGreaterThan(frontLong, frontShort * 3)
    }
}
