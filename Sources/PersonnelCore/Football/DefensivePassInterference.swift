/// A flag awarded from the actual catch contest. Kept separately so a nullified pass stays out of the stats.
public struct DefensivePassInterference: Codable, Equatable {
    public let defenderID, receiverID, airYards: Int

    func enforcedYards(from spot: Int) -> Int {
        // The game represents whole-yard spots. An end-zone flag cannot move the ball beyond the one.
        min(airYards, max(0, 99 - spot))
    }

    static func atCatchPoint(receiver: Athlete, markerFromBall: FieldCatchPoint.Arrival?,
                             receiverFromBall: FieldPoint, receiverContact: Athlete?, airYards: Int,
                             flight: Double, reachable: Bool, playedBallFirst: Bool, draw: Double) -> Self? {
        guard airYards > 1, reachable, let defender = receiverContact ?? markerFromBall?.defender else { return nil }
        let explicitContact = receiverContact != nil && !playedBallFirst ? 0.65 : 0
        var obstruction = 0.0
        if let markerFromBall, markerFromBall.defender.id == defender.id {
            let marker = FieldPoint(depth: markerFromBall.position.forward, width: markerFromBall.position.lateral)
            if let lead = handContactLead(from: marker, through: receiverFromBall) {
                // Require a visible lead over the ball, especially when the defender also got a hand on it.
                let tolerance = playedBallFirst ? 0.085 : 0.045
                let beforeBall = min(flight, lead)
                obstruction = min(1, max(0, (beforeBall - tolerance) / 0.14))
            }
            if !playedBallFirst && !markerFromBall.markerTrackedBall && receiverFromBall.depth - marker.depth > 0.25 {
                // A trailing marker who loses the ball can pull the receiver rather than reach for the throw.
                let distance = marker.distance(to: receiverFromBall)
                let pull = 0.30 * max(0, 1 - distance / 1.45)
                obstruction = max(obstruction, pull)
            }
        }
        let missesCleanReach = min(0.55, max(0.12, (100 - defender.skills.technique) * 0.010))
        guard draw < max(explicitContact, obstruction) * missesCleanReach else { return nil }
        return Self(defenderID: defender.id, receiverID: receiver.id, airYards: airYards)
    }

    /// Seconds between an extended hand reaching the receiver's body and reaching the ball.
    private static func handContactLead(from marker: FieldPoint, through receiver: FieldPoint) -> Double? {
        let toBall = marker.distance(to: FieldPoint(depth: 0, width: 0))
        guard toBall > 0 else { return nil }
        let towardDepth = -marker.depth / toBall, towardWidth = -marker.width / toBall
        let relativeDepth = receiver.depth - marker.depth, relativeWidth = receiver.width - marker.width
        let along = relativeDepth * towardDepth + relativeWidth * towardWidth
        let across = abs(relativeDepth * towardWidth - relativeWidth * towardDepth)
        let bodyRadius = 0.42
        guard along > 0, across < bodyRadius else { return nil }
        let nearEdge = max(0, along - (bodyRadius * bodyRadius - across * across).squareRoot())
        guard nearEdge < toBall, nearEdge <= 1.18 else { return nil }
        return (toBall - nearEdge) / 5.6
    }
}
