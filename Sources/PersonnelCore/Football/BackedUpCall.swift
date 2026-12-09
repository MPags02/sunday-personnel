import Foundation

/// Backed up near his own goal line, the offensive coordinator weighs the chance that a dropback ends in a safety.
/// He leans on the run to get room for the punter and, when he throws, calls the quick game so the ball is out
/// before the rush arrives. Third and long still needs a throw past the sticks, so the call moves less there.
enum BackedUpCall {
    /// How much of the passer's usual sack depth lies behind his goal line: all of it at the one, none from the ten.
    static func safetyRisk(spot: Int) -> Double {
        max(0, min(1, Double(10 - spot) / 9))
    }

    /// How far the coordinator moves off his usual run/pass mix. A more aggressive caller gives up less.
    static func passReduction(spot: Int, down: Int, distance: Int, aggression: Double) -> Double {
        let risk = safetyRisk(spot: spot)
        guard risk > 0 else { return 0 }
        let mustThrow = down >= 3 && distance >= 4
        let caution = 1.25 - 0.5 * min(1, max(0, aggression))
        return risk * (mustThrow ? 0.06 : 0.20) * caution
    }

    /// The share of backed-up dropbacks the coordinator calls as quick game in place of his usual pass concept.
    static func quickGameShare(spot: Int, down: Int, distance: Int) -> Double {
        let mustThrow = down >= 3 && distance >= 4
        return safetyRisk(spot: spot) * (mustThrow ? 0.40 : 0.80)
    }

    /// How much likelier the passer is to see the first rusher coming with the goal line at his back.
    static func rushAlert(spot: Int) -> Double {
        safetyRisk(spot: spot) * 0.25
    }
}
