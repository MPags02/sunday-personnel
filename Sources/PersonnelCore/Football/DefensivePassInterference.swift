/// A flag awarded from the actual catch contest. Kept separately so a nullified pass stays out of the stats.
public struct DefensivePassInterference: Codable, Equatable {
    public let defenderID, receiverID, airYards: Int

    func enforcedYards(from spot: Int) -> Int {
        // The game represents whole-yard spots. An end-zone flag cannot move the ball beyond the one.
        min(airYards, max(0, 99 - spot))
    }

    static func atCatchPoint(receiver: Athlete, arrival: FieldCatchPoint.Arrival?, receiverContact: Athlete?,
                             airYards: Int, flight: Double, reachable: Bool, playedBallFirst: Bool,
                             draw: Double) -> Self? {
        guard airYards > 1, reachable, !playedBallFirst,
              let defender = receiverContact ?? arrival?.defender else { return nil }
        let closest = arrival.flatMap { $0.defender.id == defender.id ? $0 : nil }
        guard receiverContact != nil || (closest?.distance ?? .infinity) < 1.05 else { return nil }

        // A close trailing defender can reach through the receiver instead of playing around him.
        let reach = closest.map { max(0, 1 - $0.distance / 1.05) } ?? 0
        let trailing = closest.map { max(0, -$0.position.forward) } ?? 0
        let exposure = receiverContact == nil ? min(1, reach + 0.45 * trailing) : 1
        let lookingForBall = closest?.markerTrackedBall == true ? 0.38 : 1
        let recoveryTime = 0.68 + 0.32 * min(1, max(0, flight))
        let technique = min(0.46, max(0.08, (100 - defender.skills.technique) * 0.007))
        guard draw < exposure * lookingForBall * recoveryTime * technique else { return nil }
        return Self(defenderID: defender.id, receiverID: receiver.id, airYards: airYards)
    }
}
