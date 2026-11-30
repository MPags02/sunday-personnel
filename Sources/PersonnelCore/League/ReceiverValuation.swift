import Foundation

public struct ReceiverValuationRead {
    public let production, opportunities, execution, job: String
    public var lines: [String] { [production, opportunities, execution, job] }
}

struct CatchabilitySample: Codable, Equatable {
    var targets = 0, catchable = 0, drops = 0

    func adding(_ other: Self) -> Self {
        CatchabilitySample(targets: targets + other.targets, catchable: catchable + other.catchable, drops: drops + other.drops)
    }
}

extension PlayerLine {
    private var hasReceivingChart: Bool {
        guard let film else { return false }
        return film.firstReads > 0 || (film.assignments?.secondRoutes?.reads ?? 0) > 0 ||
            film.catchableTargets > 0 || (film.receivingDepth?.targets ?? 0) > 0 || (film.outletTargets?.chartedTargets ?? 0) > 0
    }

    var matchedCatchability: CatchabilitySample {
        if let partialCatchability { return partialCatchability }
        guard let film, hasReceivingChart else { return CatchabilitySample() }
        if film.catchableTargets < catches {
            // Some early saves already combined untracked games with tracked ones. Each depth-charted
            // completion was catchable. With no drops and every recorded catchable throw accounted for,
            // the depth chart supplies a matched sample even if older target counts cannot be recovered.
            if let depth = film.receivingDepth, depth.targets <= targets, film.drops == 0, depth.catches == film.catchableTargets {
                return CatchabilitySample(targets: depth.targets, catchable: depth.catches)
            }
            return CatchabilitySample()
        }
        return CatchabilitySample(targets: targets, catchable: film.catchableTargets, drops: film.drops)
    }

    mutating func preserveReceivingCoverage(adding other: PlayerLine) {
        guard targets > 0 || other.targets > 0 else { return }
        let measured = matchedCatchability.adding(other.matchedCatchability)
        if measured.targets < targets + other.targets && (hasReceivingChart || other.hasReceivingChart) {
            partialCatchability = measured
        }
    }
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
        let sample = film.matchedCatchability
        let tracked = sample.targets
        let opportunities: String
        if film.targets == 0 { opportunities = "Targets · None in recent film" }
        else if tracked == 0, let tape, tape.catchableTargets > 0 {
            opportunities = "Catchable · \(tape.catchableTargets) recorded · Target coverage unknown"
        }
        else if tracked == 0 { opportunities = "Targets · \(film.targets) · Catchability uncharted" }
        else {
            let missing = film.targets - tracked
            let size = tracked < 35 ? " · Limited sample" : ""
            opportunities = "Catchable · \(sample.catchable)/\(tracked) targets" +
                (missing > 0 ? " · \(missing) uncharted" : "") + size
        }
        let separation = reads > 0 ? "Open · \(openings)/\(reads) charted reads" : "Separation uncharted"
        let hands: String
        if sample.catchable > 0 {
            hands = "\(sample.drops) \(sample.drops == 1 ? "drop" : "drops")"
        } else if let tape, tape.catchableTargets > 0 {
            hands = "\(tape.drops) recorded \(tape.drops == 1 ? "drop" : "drops")"
        } else { hands = "Hands untested" }
        let job = "\(clubs[club].name) · \(value.job) · QB \(outlook.quarterbacks)"
        return ReceiverValuationRead(production: production, opportunities: opportunities,
                                     execution: separation + " · " + hands, job: job)
    }
}
