struct InterceptionSituation {
    let quarter, seconds, defensiveLead, opponentsTimeouts: Int

    func bringItOut(_ player: Athlete, from spot: Int, closest: Double, laneThreats: Int,
                    towardsField: Double, decision: Double) -> Bool {
        let canFinish = quarter == 4 && defensiveLead > 0 && seconds <= max(3, 40 * (3 - opponentsTimeouts))
        // In overtime the trailing side has used its reply, so this interception ends the game.
        if canFinish || (quarter >= 5 && defensiveLead > 0) { return false }
        let noOffensiveSnap = quarter == 4 && defensiveLead < 0 && seconds <= 5
        let crossingPlane = spot == 0 ? 2.0 + towardsField * 0.45 : 0.0
        let returnValue = 14.35 + crossingPlane + min(7, closest) * 2.25 + towardsField
            - Double(min(3, laneThreats)) * 1.3 + (player.skills.speed - 70) * 0.075
        let caution = (player.skills.awareness - 68) * 0.035
        let pressure = quarter >= 4 && defensiveLead > 0 && seconds <= 120 ? 3.0 : 0
        let threshold = 20.0 - Double(spot) + caution + pressure - (noOffensiveSnap ? 11 : 0)
        return returnValue + (decision - 0.5) * 7 > threshold
    }
}
