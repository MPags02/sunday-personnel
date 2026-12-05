/// A flag awarded from the actual catch contest. Kept separately so a nullified pass stays out of the stats.
public struct DefensivePassInterference: Codable, Equatable {
    public let defenderID, receiverID, airYards: Int
    public var restrictedDuringFlight: Bool? = nil

    private static let bodyRadius = 0.42

    struct FlightContact {
        let defender: Athlete
        // Both positions are relative to the runner's stem at the respective time.
        let start, finish: FieldPoint
        let watchesBall: Bool

        func restriction(over flight: Double) -> Double {
            guard flight > 0.15 else { return 0 }
            let findsBall = watchesBall ? max(0.16, 0.28 - (defender.skills.awareness - 65) * 0.004) : flight
            let interval = flight / 12
            let minimumContact = 0.085
            let receiver = FieldPoint(depth: 0, width: 0)
            let bodyRadius = DefensivePassInterference.bodyRadius
            var constrained = 0.0
            var trailingContact = 0.0
            for step in 1...12 {
                let fraction = (Double(step) - 0.5) / 12
                let time = fraction * flight
                guard time > 0.06, time < flight - 0.045 else { continue }
                let depth = start.depth + fraction * (finish.depth - start.depth)
                let width = start.width + fraction * (finish.width - start.width)
                let marker = FieldPoint(depth: depth, width: width)
                let distance = marker.distance(to: receiver)
                if time < findsBall {
                    // A trailing or level defender can pin the near shoulder before locating the ball.
                    if depth < 0.24 && abs(width) < 0.76 && distance < 1.18 {
                        constrained += interval
                    }
                } else if depth < 0 && abs(width) < bodyRadius && distance < 2 * bodyRadius {
                    // Sustained contact directly through the receiver's back can still restrict the catch.
                    trailingContact += interval
                }
            }
            // A single overlapping sample can be an incidental brush even on a long throw.
            if trailingContact > max(minimumContact, interval) {
                constrained += trailingContact
            }
            return min(0.7, max(0, (constrained - minimumContact) / 0.28))
        }
    }

    func enforcedYards(from spot: Int) -> Int {
        // The game represents whole-yard spots. An end-zone flag cannot move the ball beyond the one.
        min(airYards, max(0, 99 - spot))
    }

    static func atCatchPoint(receiver: Athlete, defendersFromBall: [FieldCatchPoint.Arrival],
                             receiverFromBall: FieldPoint, receiverContact: Athlete?, airYards: Int,
                             flight: Double, reachable: Bool, ballPlayedBy: Int?, draw: Double,
                             flightContact: FlightContact? = nil) -> Self? {
        guard airYards > 1 && reachable else { return nil }

        func missedLeverage(_ defender: Athlete) -> Double {
            min(0.55, max(0.12, (100 - defender.skills.technique) * 0.010))
        }
        func explicitContact(_ defender: Athlete) -> Double {
            receiverContact?.id == defender.id && ballPlayedBy != defender.id ? 0.65 : 0
        }
        let restrictions = defendersFromBall.map { arrival in
            let defender = arrival.defender
            let playedBallFirst = ballPlayedBy == defender.id
            let marker = FieldPoint(depth: arrival.position.forward, width: arrival.position.lateral)
            var obstruction = 0.0
            if let lead = handContactLead(from: marker, through: receiverFromBall) {
                // Require a visible lead over the ball, especially when this same defender played it.
                let tolerance = playedBallFirst ? 0.085 : 0.045
                let beforeBall = min(flight, lead)
                obstruction = min(1, max(0, (beforeBall - tolerance) / 0.14))
            }
            if !playedBallFirst && !arrival.markerTrackedBall && receiverFromBall.depth - marker.depth > 0.25 {
                // A trailing marker who loses the ball can pull the receiver instead of playing it.
                let distance = marker.distance(to: receiverFromBall)
                let pull = 0.30 * max(0, 1 - distance / 1.45)
                obstruction = max(obstruction, pull)
            }
            return (defender: defender, chance: missedLeverage(defender) * max(explicitContact(defender), obstruction))
        }
        var nearCatch = restrictions.max { $0.chance < $1.chance }
        if let receiverContact, !defendersFromBall.contains(where: { $0.defender.id == receiverContact.id }) {
            let contact = missedLeverage(receiverContact) * explicitContact(receiverContact)
            if contact > (nearCatch?.chance ?? 0) { nearCatch = (receiverContact, contact) }
        }
        let nearCatchChance = nearCatch?.chance ?? 0
        let inFlight = flightContact.map { missedLeverage($0.defender) * $0.restriction(over: flight) } ?? 0
        let restrictedEarly = inFlight > nearCatchChance
        let defender = restrictedEarly ? flightContact?.defender : nearCatch?.defender
        guard let defender, draw < max(nearCatchChance, inFlight) else { return nil }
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
        guard along > 0, across < bodyRadius else { return nil }
        let nearEdge = max(0, along - (bodyRadius * bodyRadius - across * across).squareRoot())
        guard nearEdge < toBall, nearEdge <= 1.18 else { return nil }
        return (toBall - nearEdge) / 5.6
    }
}
