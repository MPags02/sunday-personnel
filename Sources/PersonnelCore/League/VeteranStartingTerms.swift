import Foundation

extension RivalMarketSearch {
    /// A rival can exchange guaranteed future pay for a lower annual bill and continued control of a starter.
    static func veteranStartingTerms(short: Deal, years: Int, guaranteePercent: Int, player: Athlete,
                                     club: GameClub, incumbent: Double, value: Valuation, agent: @autoclosure () -> Valuation,
                                     room: [Int], market: LeagueMarket) -> Deal? {
        guard years >= 3, years > short.years, years <= room.count,
              value.expectedRole >= 0.80, value.coachPrefers == nil, value.undraftedOffer == nil,
              let work = market.lastSeason[player.id]?.positionSnaps(at: player.position), work > 0 else { return nil }
        let finalGrade = DraftCapital.incumbent(grade: Int(value.projectedGrade.rounded()), age: player.age + years - 1,
                                               control: years, at: player.position)
        guard Double(finalGrade) > incumbent else { return nil }
        let agentValue = agent()
        let target = market.acceptanceTarget(for: agentValue)
        let annual = min(short.originalAnnual, value.estimate, room.prefix(years).min() ?? 0)
        guard let longer = try? Deal(annual: annual, years: years, guaranteed: annual * years * guaranteePercent / 100, shape: .even),
              longer.guaranteed > short.guaranteed,
              Evaluation.appeal(of: longer, to: player, club: club, value: agentValue) >= target else { return nil }

        let specialist = player.position == .k || player.position == .p
        let laterPeak = specialist || player.position == .qb
        let evidence = min(1, Double(work) / (specialist ? 100 : 600))
        // Among established NFL starters entering their thirties, passers and kicking specialists
        // more often kept a regular workload in subsequent seasons. A partial season gives less assurance.
        let rate = (laterPeak ? 0.88 : 0.72) - Double(max(0, player.age - 30)) * (laterPeak ? 0.015 : 0.025)
        let continuation = max(0, rate) * evidence * value.expectedRole
        let expectedSeasons = (0..<years).map { pow(continuation, Double($0)) }
        let guaranteedWithoutRole = zip(expectedSeasons, longer.releaseCharges).reduce(0.0) {
            $0 + (1 - $1.0) * Double($1.1)
        }
        // Losing a short offer leaves the incumbent in the job. Risk at most the value of one
        // season's upgrade and never guarantee more than the work the club expects to get.
        let incumbentPrice = Evaluation.annualEstimate(for: player, grade: incumbent, opportunity: value.expectedRole, cap: market.cap)
        let playerPrice = Evaluation.annualEstimate(for: player, grade: value.projectedGrade, opportunity: value.expectedRole, cap: market.cap)
        let upgradeValue = Double(value.estimate) * max(0, 1 - Double(incumbentPrice) / Double(playerPrice))
        guard guaranteedWithoutRole <= upgradeValue,
              Double(longer.guaranteed) <= expectedSeasons.reduce(0, +) * Double(value.estimate) else { return nil }
        return longer
    }
}
