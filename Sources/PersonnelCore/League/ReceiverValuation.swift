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

    public func receiverValuationRead(for player: Athlete, club: Int, value: Valuation) -> ReceiverValuationRead? {
        guard let outlook = value.receiving else { return nil }
        let film = recentContractFilm(player.id)
        let tape = film.film
        let second = tape?.assignments?.secondRoutes
        let reads = (tape?.firstReads ?? 0) + (second?.reads ?? 0)
        let openings = (tape?.wonWindow ?? 0) + (second?.openings ?? 0)
        let production = "Recent production · \(film.catches) \(film.catches == 1 ? "catch" : "catches") · \(film.receivingYards) yd"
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
