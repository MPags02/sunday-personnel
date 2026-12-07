import Foundation

extension StaffPlan {
    /// Keep the same preference and random draw while making a clear situational read more consistent.
    func fourthDownChoiceProbability(_ probability: Double) -> Double {
        guard let scale = fourthDownDecisionScale, scale != 1, probability > 0, probability < 1 else { return probability }
        return 1 / (1 + pow((1 - probability) / probability, scale))
    }

    /// On a short fourth down, compare the conversion with the field position
    /// a punt buys or the points available from this kicker.
    func keepShortDrive(spot: Int, distance: Int, margin: Int, quarter: Int, seconds: Int,
                        timeouts: Int, opponentTimeouts: Int, kicker: Placekicking,
                        offense: AvailableRoster, defense: AvailableRoster, draw: Double) -> Bool {
        guard (1...2).contains(distance) else { return false }
        let oneYard = distance == 1
        let expectedFlight = puntFlight(for: offense.specialist(.p), toGoal: 100 - spot).expectedFlight
        let landingFromGoal = Double(100 - spot) - expectedFlight
        let limitedPunt = min(1, max(0, (16 - landingFromGoal) / 21))
        let territory = (Double(spot) - (oneYard ? 36.5 : 54)) / (oneYard ? 7.5 : 6.8)
            + limitedPunt * (oneYard ? 0.38 : 1.3)

        // The coach considers the short-yardage players available before sending a unit onto the field.
        let center = offense.byPosition[.c]?.first?.skills.power ?? 48
        let back = offense.byPosition[.rb]?.first?.skills.power ?? 48
        let tackle = defense.byPosition[.dt]?.first.map { offense.read($0).power } ?? 48
        let inside = ((center + back) * 0.5 - tackle) * (oneYard ? 0.016 : 0.008)
        let emergency = offense.byPosition[.qb]?.first == nil ? 0.52 : 0
        let staff = ((fourthDownWillingness ?? aggression) - 0.62) * 2.9
        let conversionChoice = 1 / (1 + exp(-territory - staff - inside + emergency))

        let kickDistance = 117 - spot
        let rangeToSpare = Double(max(0, kicker.range - kickDistance + 1))
        let fieldGoal = kicker.accuracy(from: kickDistance) * (1 - exp(-rangeToSpare / 6))
        let nearGoal = Double(max(0, spot - 87)) / 12
        var keep = conversionChoice * (1 - fieldGoal * (oneYard ? 0.19 : 0.54)) + nearGoal * 0.09
        if quarter == 4 && margin < -3 {
            // Giving the ball away spends part of an opponent's drive and the next scoring drive.
            let deficit = -margin
            let scoresNeeded = (deficit + 7) / 8
            let timeForDrives = Double(seconds + 14 * timeouts + (seconds > 120 ? 15 : 0)) / 310
            let riskOfRunningOut = 1 / (1 + exp((timeForDrives - Double(scoresNeeded) - 0.40) * 1.15))
            let scoringPosition = min(1, max(0, Double(spot - 40) / 28))
            let keepPossession = riskOfRunningOut + (1 - riskOfRunningOut) * scoringPosition * 0.55
            let kickCutsScoresNeeded = (deficit - 3 + 7) / 8 < scoresNeeded
            let kickValue = kickCutsScoresNeeded ? fieldGoal * 0.32 : 0
            keep += (1 - keep) * keepPossession * (1 - kickValue)
        }
        if quarter == 4 && (-3 ... -1).contains(margin) && seconds <= 300 {
            keep -= fieldGoal * 0.50 * Double(300 - seconds) / 300
        }
        if quarter == 4 && margin > 0 {
            let shortFieldRisk = min(1, max(0, Double(58 - spot) / 30))
            let protectsLead = margin <= 3 || (margin + 10) / 8 > (margin + 7) / 8
            let kickSecurity = fieldGoal * (protectsLead ? 0.36 : 0.10)
            keep *= 1 - min(0.54, kickSecurity + shortFieldRisk * 0.30)
            // The first down can run out the clock. A makeable kick that changes the
            // number of scores needed gives the staff another way to protect its lead.
            if spot + distance > 3 && seconds <= max(0, (3 - opponentTimeouts) * 39) {
                keep += (1 - keep) * 0.40 * (1 - (protectsLead ? fieldGoal : 0))
            }
        }
        return draw < max(0.01, min(0.98, fourthDownChoiceProbability(keep)))
    }
}
