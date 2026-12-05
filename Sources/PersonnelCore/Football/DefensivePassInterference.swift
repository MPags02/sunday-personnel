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

    static func atCatchPoint(receiver: Athlete, defendersFromBall: [FieldCatchPoint.Arrival],
                             receiverFromBall: FieldPoint, receiverContact: Athlete?, airYards: Int,
                             flight: Double, reachable: Bool, ballPlayedBy: Int?, draw: Double,
                             flightContact: FlightContact? = nil) -> Self? {
        guard airYards > 1 && reachable else { return nil }
        InterferenceTrace.count("in interference model", depth: airYards)
        if !defendersFromBall.isEmpty { InterferenceTrace.count("charted arrivals", depth: airYards) }
        if receiverContact != nil { InterferenceTrace.count("explicit receiver contact", depth: airYards) }
        if ballPlayedBy != nil { InterferenceTrace.count("physical ball contact", depth: airYards) }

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
        if nearCatchChance > 0 { InterferenceTrace.count("reach or pull at catch", depth: airYards) }
        if let flightContact {
            InterferenceTrace.count("assigned marker along route", depth: airYards)
            if inFlight > 0 { InterferenceTrace.count("restriction before ball tracking", depth: airYards) }
            if flightContact.watchesBall {
                let fullFlight = FlightContact(defender: flightContact.defender, start: flightContact.start,
                                                finish: flightContact.finish, watchesBall: false)
                if inFlight == 0, fullFlight.restriction(over: flight) > 0 {
                    InterferenceTrace.count("physical overlap after ball tracking", depth: airYards)
                }
            }
        }
        let restrictedEarly = inFlight > nearCatchChance
        let defender = restrictedEarly ? flightContact?.defender : nearCatch?.defender
        guard let defender, draw < max(nearCatchChance, inFlight) else { return nil }
        InterferenceTrace.count(restrictedEarly ? "in-flight flag" : "catch-point flag", depth: airYards)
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
