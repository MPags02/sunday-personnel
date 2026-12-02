import Foundation

/// Where the intended receiver was when his marker secured the pass. It comes from the same leverage,
/// flight and stride the pass resolver uses for a completed catch on that throw.
public struct InterceptionStart: Codable, Equatable {
    public let defenderID: Int
    /// Yards from the ball towards the passing team's goal. Negative when the receiver is past the
    /// interceptor and must turn back.
    public let receiverForward: Double
    /// Yards across from the ball.
    public let receiverAcross: Double
    /// The receiver's speed upfield as the ball arrived.
    public let receiverPace: Double
    /// The marker saw the throw and drove on the ball.
    public let drove: Bool

    /// A marker who was underneath the route and drove on the throw is already running back the other way.
    var undercut: Bool { drove && receiverForward < -0.30 }

    static func chart(receiver: Athlete, marker: Athlete, shell: Coverage, air: Int, vertical: Bool,
                      lead: Double, placement: Double, pattern: VerticalPattern?, breaksAtMarker: Bool,
                      seed: UInt64) -> InterceptionStart {
        let charted = FieldCatchPoint.marker(receiver: receiver, defender: marker, shell: shell, air: air,
                                             vertical: vertical, lead: lead, seed: seed)
        let contact = RouteCatchRun.Contact(receiver: receiver, marker: charted.arrival,
            placement: placement, vertical: vertical, pattern: pattern, breaksAtMarker: breaksAtMarker,
            air: air, lead: lead)
        // The marker is at the ball, so the receiver is where the same marker position puts him.
        let position = charted.arrival.position
        return InterceptionStart(defenderID: marker.id, receiverForward: position.forward,
            receiverAcross: position.lateral, receiverPace: contact.upfieldPace, drove: charted.sawFlight)
    }
}
