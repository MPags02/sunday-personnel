import Foundation

public struct ReceiverValuationRead {
    public let production, opportunities, execution, job: String
    public var lines: [String] { [production, opportunities, execution, job] }
}

extension Career {
    func recentContractFilm(_ player: Int) -> PlayerLine {
        var film = market?.lastSeason[player] ?? PlayerLine()
        if let current = statistics[player] { film.add(current) }
        return film
    }

    func contractFilmPeriod(_ player: Int) -> String? {
        // A dressed player can have an empty box score. Older lines can have production without snaps.
        func hasFilm(_ line: PlayerLine?) -> Bool {
            guard let line else { return false }
            return line.snaps > 0 || line != PlayerLine()
        }
        let previous = hasFilm(market?.lastSeason[player]), current = hasFilm(statistics[player])
        guard previous || current else { return nil }
        let first = previous ? personnelYear - 1 : year
        let years = current && first != year ? "\(first)–\(year) regular seasons" : "\(first) regular season"
        // The market evaluates the player's league-wide totals, including work before a trade.
        return years + " · All clubs"
    }

    public func receiverValuationRead(for player: Athlete, club: Int, value: Valuation) -> ReceiverValuationRead? {
        guard let outlook = value.receiving else { return nil }
        let film = recentContractFilm(player.id)
        let tape = film.film
        let second = tape?.assignments?.secondRoutes
        let reads = (tape?.firstReads ?? 0) + (second?.reads ?? 0)
        let openings = (tape?.wonWindow ?? 0) + (second?.openings ?? 0)
        let production = contractFilmPeriod(player.id).map { "\($0) · \(film.catches) \(film.catches == 1 ? "catch" : "catches") · \(film.receivingYards) yd" }
            ?? "No recent regular-season film"
        // Older saves can carry box scores from before receivers had tracking.
        let samples = [market?.lastSeason[player.id], statistics[player.id]].compactMap { $0 }
        let tracked = samples.filter { sample in
            guard let chart = sample.film else { return false }
            return chart.firstReads > 0 || (chart.assignments?.secondRoutes?.reads ?? 0) > 0 ||
                chart.catchableTargets > 0 || (chart.receivingDepth?.targets ?? 0) > 0
        }.reduce(0) { $0 + $1.targets }
        let opportunities: String
        if film.targets == 0 { opportunities = "Targets · None in recent film" }
        else if tracked == 0 { opportunities = "Targets · \(film.targets) · Catchability uncharted" }
        else {
            let missing = film.targets - tracked
            let sample = tracked < 35 ? " · Limited sample" : ""
            opportunities = "Catchable · \(tape?.catchableTargets ?? 0)/\(tracked) targets" +
                (missing > 0 ? " · \(missing) uncharted" : "") + sample
        }
        let separation = reads > 0 ? "Open · \(openings)/\(reads) charted reads" : "Separation uncharted"
        let hands: String
        if let tape, tape.catchableTargets > 0 { hands = "\(tape.drops) \(tape.drops == 1 ? "drop" : "drops")" }
        else { hands = "Hands untested" }
        let job = "\(clubs[club].name) · \(value.job) · QB \(outlook.quarterbacks)"
        return ReceiverValuationRead(production: production, opportunities: opportunities,
                                     execution: separation + " · " + hands, job: job)
    }
}
