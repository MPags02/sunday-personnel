import Foundation

extension Career {
    /// Price a short contract before moving on from an established starter. The same
    /// healthy supporting cast is used to compare every passer under team control.
    func startingQuarterbackBridge(_ player: Athlete, for club: Int, in ledger: LeagueMarket,
                                   value: Valuation, room: Int) -> Deal? {
        guard player.position == .qb, value.expectedRole >= 0.8, room >= 750,
              clubs[club].depth(at: .qb).first?.id == player.id,
              let film = ledger.lastSeason[player.id], film.attempts >= 140 else { return nil }
        let recovery = MedicalCalendar.beforeContract(phase: .retention, week: week, played: completedPreseasonGames, offset: 0)
        guard player.weeksOut <= recovery else { return nil }
        let target = Double(value.estimate) * 1.02
        guard let terms = Evaluation.leastExpensiveTerms(upTo: min(room, value.estimate), terms: { salary in
            try! Deal(annual: salary, years: 1, guaranteed: salary, shape: .even)
        }, accepted: { Evaluation.appeal(of: $0, to: player, club: clubs[club], value: value) >= target }) else { return nil }

        let roster = clubs[club].includingInjuredReserve(ledger.reserves)
        let available = roster.depth(at: .qb).filter { passer in
            passer.weeksOut <= recovery && (passer.id == player.id || (ledger.contracts[passer.id]?.years ?? 0) > 0)
        }
        var practiceRoster = self
        practiceRoster.clubs[club].players.removeAll { $0.position == .qb }
        for var passer in available {
            passer.weeksOut = 0
            practiceRoster.clubs[club].players.append(passer)
        }
        let practice = practiceRoster.passingEnvironment(for: club)
        guard let incumbent = practice.rosterProjection(for: player.id) else { return nil }
        let next = available.filter { $0.id != player.id }.compactMap { practice.rosterProjection(for: $0.id)?.turnoverAdjustedPracticeYards }.max()
        let replacement = next ?? 5.5
        let scramble = film.rushUsage?.runs[.scramble]
        let dropbacks = film.attempts + film.sacksTaken + (scramble?.carries ?? 0)
        let net = Double(film.passYards + (scramble?.yards ?? 0) - 6 * film.sacksTaken - 40 * film.interceptions)
        guard incumbent.turnoverAdjustedPracticeYards > replacement, net / Double(dropbacks) > replacement else { return nil }
        return terms
    }
}
