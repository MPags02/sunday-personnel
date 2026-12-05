/// A flag awarded from the actual catch contest. Kept separately so a nullified pass stays out of the stats.
public struct DefensivePassInterference: Codable, Equatable {
    public let defenderID, receiverID, airYards: Int
    public var restrictedDuringFlight: Bool? = nil

    struct FlightContact {
        let defender: Athlete
        // Both positions are relative to the runner's stem at the respective time.
        let start, finish: FieldPoint
        let watchesBall: Bool

        func restriction(over flight: Double) -> Double {
            guard flight > 0.15 else { return 0 }
            // A player turning to find the ball can make a legitimate reach from that point on.
            let findsBall = watchesBall ? max(0.16, 0.28 - (defender.skills.awareness - 65) * 0.004) : flight
            let interval = flight / 12
            var constrained = 0.0
            for step in 1...12 {
                let fraction = (Double(step) - 0.5) / 12
                let time = fraction * flight
                guard time > 0.06, time < min(findsBall, flight - 0.045) else { continue }
                let depth = start.depth + fraction * (finish.depth - start.depth)
                let width = start.width + fraction * (finish.width - start.width)
                // A trailing or level defender can pin the near shoulder. Space beside the
                // route or a defender already in front of the receiver is a clean lane.
                let marker = FieldPoint(depth: depth, width: width)
                if depth < 0.24 && abs(width) < 0.76 && marker.distance(to: FieldPoint(depth: 0, width: 0)) < 1.18 {
                    constrained += interval
                }
            }
            // A brush (less than a short hand fight) does not materially take away a route.
            return min(0.7, max(0, (constrained - 0.085) / 0.28))
        }
    }

    func enforcedYards(from spot: Int) -> Int {
        // The game represents whole-yard spots. An end-zone flag cannot move the ball beyond the one.
        min(airYards, max(0, 99 - spot))
    }

    static func atCatchPoint(receiver: Athlete, markerFromBall: FieldCatchPoint.Arrival?,
                             receiverFromBall: FieldPoint, receiverContact: Athlete?, airYards: Int,
                             flight: Double, reachable: Bool, playedBallFirst: Bool, draw: Double,
                             flightContact: FlightContact? = nil) -> Self? {
        guard airYards > 1 && reachable else { return nil }
        let arrivedDefender = receiverContact ?? markerFromBall?.defender
        let explicitContact = receiverContact != nil && !playedBallFirst ? 0.65 : 0
        var obstruction = 0.0
        if let markerFromBall, markerFromBall.defender.id == arrivedDefender?.id {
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
        func missedLeverage(_ defender: Athlete) -> Double {
            min(0.55, max(0.12, (100 - defender.skills.technique) * 0.010))
        }
        let nearCatch = arrivedDefender.map { missedLeverage($0) * max(explicitContact, obstruction) } ?? 0
        let inFlight = flightContact.map { missedLeverage($0.defender) * $0.restriction(over: flight) } ?? 0
        let restrictedEarly = inFlight > nearCatch
        let defender = restrictedEarly ? flightContact?.defender : arrivedDefender
        guard let defender, draw < max(nearCatch, inFlight) else { return nil }
        return Self(defenderID: defender.id, receiverID: receiver.id, airYards: airYards,
                    restrictedDuringFlight: restrictedEarly ? true : nil)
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
