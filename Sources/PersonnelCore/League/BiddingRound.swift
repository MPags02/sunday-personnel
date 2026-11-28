import Foundation

public enum BidOutcome: String, Codable {
    case signed = "Signed with your club", elsewhere = "Signed elsewhere", countered = "Agent countered"
    case declined = "Player declined", fallback = "Fallback withdrawn", cap = "Insufficient cap room", full = "Roster full"
    case replacementUnavailable = "Agreed roster move unavailable"
}

public struct SpringBid: Codable, Equatable {
    public let terms: Deal
    public let outcome: BidOutcome
    public let counter: Deal?
}

public struct SpringMarketEntry: Codable, Equatable, Identifiable {
    public var id: Int { player.id }
    public let player: Athlete
    public let signing: SigningReport?
    public let bid: SpringBid?

    public func card(in career: Career, year: Int, observer: Int, showBid: Bool) -> PlayerCardFace {
        let terms = signing?.terms ?? (showBid ? bid?.terms : nil)
        let salary = terms.map { String(format: "$%.2fM", Double($0.originalAnnual) / 1_000) } ?? "—"
        return PlayerCardFace(player, career: career.id, affiliation: signing.map { career.clubs[$0.club].name } ?? "Free agent",
            edition: "\(year) free agency", grade: String(Evaluation.grade(player, observer: observer)), gradeLabel: "Staff grade",
            context: salary, contextLabel: signing == nil ? "Offered per year" : "Signed per year")
    }

    public func report(clubs: [GameClub], showBid: Bool) -> [String] {
        var lines: [String] = []
        if showBid, let bid {
            lines.append("\(bid.outcome.rawValue) · Your offer was \(bid.terms.marketSummary).")
            if let counter = bid.counter { lines.append("Agent's counter · \(counter.marketSummary)") }
        }
        if let signing {
            let count = signing.bidders
            lines.append("\(clubs[signing.club].name) signed him for \(signing.terms.marketSummary).")
            lines.append("\(count) cap-backed \(count == 1 ? "bid" : "bids"). \(signing.reason)")
        }
        return lines
    }
}

public extension Deal {
    var marketSummary: String {
        let pay = String(format: "$%.2fM", Double(originalAnnual) / 1_000)
        let security = String(format: "$%.2fM", Double(guaranteed) / 1_000)
        let term = years == 1 ? "one year" : "\(years) years"
        return "\(term) at \(pay) per year, \(security) guaranteed"
    }
}

public struct SpringBiddingRound: Codable, Equatable {
    public let year, number, managedClub: Int
    public let entries: [SpringMarketEntry]
    public var signingCount: Int { entries.filter { $0.signing != nil }.count }
    public var contestedCount: Int { entries.filter { ($0.signing?.bidders ?? 0) > 1 }.count }
    public var title: String { "\(year) free agency · Round \(number)" }
    public var summary: String { "\(signingCount) signed · \(contestedCount) had competing offers" }

    static func capture(_ market: LeagueMarket, year: Int, user: Int, agents: [Int: Athlete],
                        signed: Set<Int>, outcomes: [Int: BidOutcome]) -> Self {
        let own: [SpringMarketEntry] = market.offers.compactMap { offer in
            let id = offer.playerID
            guard offer.clubID == user, let player = agents[id], let outcome = outcomes[id] else { return nil }
            let counter = outcome == .countered ? market.counters?[id]?.terms : nil
            return SpringMarketEntry(player: player, signing: signed.contains(id) ? market.signings?[id] : nil,
                bid: SpringBid(terms: offer.deal, outcome: outcome, counter: counter))
        }
        let others = signed.subtracting(own.map(\.id)).compactMap { id -> SpringMarketEntry? in
            guard let player = agents[id], let signing = market.signings?[id] else { return nil }
            return SpringMarketEntry(player: player, signing: signing, bid: nil)
        }.sorted {
            let a = $0.signing!, b = $1.signing!
            if a.bidders != b.bidders { return a.bidders > b.bidders }
            if a.terms.originalAnnual != b.terms.originalAnnual { return a.terms.originalAnnual > b.terms.originalAnnual }
            return $0.id < $1.id
        }
        return Self(year: year, number: market.round, managedClub: user, entries: own + others)
    }
}
