import Foundation

public enum BidOutcome: String, Codable {
    case signed = "Signed with your club", elsewhere = "Signed elsewhere", countered = "Agent countered"
    case declined = "Player declined", fallback = "Fallback withdrawn", cap = "Insufficient cap room", full = "Roster full"
    case replacementUnavailable = "Agreed roster move unavailable"
    case waiting = "Listening to other clubs"
}

public struct SpringBid: Codable, Equatable {
    public let terms: Deal
    public let outcome: BidOutcome
    public let counter: Deal?
    public let interestedClub: Int?
    public var earlierResponse: BidOutcome?
    /// The signing player's comparison with this club, available only on new, simultaneous final bids.
    var personalResponse: String?
}

public struct SpringMarketEntry: Codable, Equatable, Identifiable {
    public var id: Int { player.id }
    public let player: Athlete
    public let signing: SigningReport?
    public let bid: SpringBid?
    var filedRange: String?
    var rangeObserver: Int?

    public func canRevisitInterest(in market: LeagueMarket?) -> Bool {
        bid?.outcome == .waiting && market?.phase == .freeAgency && market?.freeAgents.contains { $0.id == id } == true
    }

    /// The submitting club reads the same dated assessment in the results list and on the card.
    public func marketLine(in career: Career, observer: Int) -> MarketLine {
        guard rangeObserver == observer, let filedRange else {
            return career.marketLine(for: player, observer: observer)
        }
        // The filed text is the assessment on the day of the round. Whether it was a read is asked of the club's
        // knowledge of him, not of the text.
        return MarketLine(position: player.position, name: player.name, range: filedRange,
                          read: !career.proScoutingReport(for: player, observer: observer).known)
    }

    public func card(in career: Career, year: Int, observer: Int, showBid: Bool) -> PlayerCardFace {
        let terms = signing?.terms ?? (showBid ? bid?.terms : nil)
        let salary = terms.map { String(format: "$%.2fM", Double($0.originalAnnual) / 1_000) } ?? "None"
        let grade = marketLine(in: career, observer: observer).range
        return PlayerCardFace(player, career: career.id, affiliation: signing.map { career.clubs[$0.club].name } ?? "Free agent",
            edition: "\(year) free agency", grade: grade, gradeLabel: Int(grade) == nil ? "Scout range" : "Known OVR",
            context: salary, contextLabel: signing == nil ? "Offered per year" : "Signed per year")
    }

    public func report(clubs: [GameClub], showBid: Bool) -> [String] {
        var lines: [String] = []
        if showBid, let bid {
            if let prior = bid.earlierResponse {
                let response = prior == .waiting ? "He waited to hear other bids" : "Your earlier offer fell short"
                lines.append("\(response) · \(bid.terms.marketSummary)")
            } else if bid.outcome == .waiting, let club = bid.interestedClub, clubs.indices.contains(club) {
                lines.append("Starting-role inquiry · \(clubs[club].name)")
                lines.append("Your offer · \(bid.terms.marketSummary)")
            } else {
                lines.append("\(bid.outcome.rawValue) · Your offer was \(bid.terms.marketSummary).")
            }
            if let counter = bid.counter { lines.append("Agent's counter · \(counter.marketSummary)") }
        }
        if let signing {
            if !showBid || bid?.outcome != .signed || bid?.terms != signing.terms {
                lines.append("\(clubs[signing.club].name) signed him for \(signing.terms.marketSummary).")
            }
            let reason: String
            if showBid, let bid, bid.outcome != .signed {
                reason = bid.personalResponse ?? "Final offers · " + signing.reason
            } else {
                reason = signing.reason
            }
            lines.append(signing.bidderSummary + ". " + reason)
        }
        return lines
    }
}

public extension SigningReport {
    var reportedBidderCount: Int { roundBidders ?? bidders }

    var bidderSummary: String {
        let clubs = reportedBidderCount == 1 ? "club" : "clubs"
        guard let roundBidders else { return "\(bidders) \(clubs) at signing" }
        if roundBidders != bidders { return "\(roundBidders) clubs bid this round · \(bidders) at signing" }
        return "\(roundBidders) \(clubs) bid this round"
    }
}

public extension Deal {
    var marketSummary: String {
        let pay = String(format: "$%.2fM", Double(originalAnnual) / 1_000)
        let security = String(format: "$%.2fM", Double(guaranteed) / 1_000)
        let term = years == 1 ? "one year" : "\(years) years"
        if let partialSeasonPay { return "\(partialSeasonPay) · \(security) guaranteed" }
        return "\(term) at \(pay) per year, \(security) guaranteed"
    }
}

public struct SpringBiddingRound: Codable, Equatable {
    public let year, number, managedClub: Int
    public let entries: [SpringMarketEntry]
    public var signingCount: Int { entries.filter { $0.signing != nil }.count }
    public var contestedCount: Int { entries.filter { ($0.signing?.reportedBidderCount ?? 0) > 1 }.count }
    public var title: String { "\(year) free agency · Round \(number)" }
    public var summary: String { "\(signingCount) signed · \(contestedCount) drew multiple bids" }

    public func hasCurrentActions(in career: Career) -> Bool {
        guard career.userClub == managedClub, career.staffOffice?.retired != true,
              year == career.personnelYear, let ledger = career.market,
              [.freeAgency, .draft, .camp].contains(ledger.phase),
              let latest = ledger.lastBiddingRound else { return false }
        return latest.year == year && latest.number == number && latest.managedClub == managedClub
    }

    static func capture(_ market: LeagueMarket, year: Int, user: Int, agents: [Int: Athlete],
                        signed: Set<Int>, outcomes: [Int: BidOutcome], interestedClubs: [Int: Int] = [:],
                        earlierResponses: [Int: BidOutcome] = [:], personalResponses: [Int: String] = [:],
                        scoutRange: (Athlete) -> String) -> Self {
        let own: [SpringMarketEntry] = market.offers.compactMap { offer in
            let id = offer.playerID
            guard offer.clubID == user, let player = agents[id], let outcome = outcomes[id] else { return nil }
            let counter = outcome == .countered ? market.counters?[id]?.terms : nil
            return SpringMarketEntry(player: player, signing: signed.contains(id) ? market.signings?[id] : nil,
                bid: SpringBid(terms: offer.deal, outcome: outcome, counter: counter,
                               interestedClub: outcome == .waiting ? interestedClubs[id] : nil,
                               earlierResponse: earlierResponses[id], personalResponse: personalResponses[id]))
        }
        let others = signed.subtracting(own.map(\.id)).compactMap { id -> SpringMarketEntry? in
            guard let player = agents[id], let signing = market.signings?[id] else { return nil }
            return SpringMarketEntry(player: player, signing: signing, bid: nil)
        }.sorted {
            let a = $0.signing!, b = $1.signing!
            if a.reportedBidderCount != b.reportedBidderCount { return a.reportedBidderCount > b.reportedBidderCount }
            if a.terms.originalAnnual != b.terms.originalAnnual { return a.terms.originalAnnual > b.terms.originalAnnual }
            return $0.id < $1.id
        }
        let entries = (own + others).map { entry in
            var filed = entry
            filed.filedRange = scoutRange(entry.player)
            filed.rangeObserver = user
            return filed
        }
        return Self(year: year, number: market.round, managedClub: user, entries: entries)
    }
}

public struct SigningDepth {
    public let current: String
    public let placement: Placement?

    public struct Placement {
        public let action: String
        public let key: String
        let rank: Int
    }
}

extension GameClub {
    /// Keep incumbents ahead on tied grades and preserve their relative order.
    func preferredNewcomerRank(for player: Athlete, aheadOf depth: ArraySlice<Athlete>, grade: (Athlete) -> Int) -> Int? {
        let arrivalGrade = grade(player)
        return depth.firstIndex { grade($0) < arrivalGrade }
    }
}

public extension Career {
    func signingDepth(for playerID: Int) -> SigningDepth? {
        guard let club = userClub, let round = market?.lastBiddingRound, round.hasCurrentActions(in: self),
              let entry = round.entries.first(where: { $0.id == playerID }),
              entry.bid?.outcome == .signed, entry.signing?.club == club else { return nil }
        // Only the new signing's suggested slot uses the staff read. The GM's own order is never changed here.
        return newcomerDepth(for: entry.player, at: club, context: "\(round.year)/\(round.number)") {
            staffGrade(of: $0, for: club)
        }
    }

    internal func newcomerDepth(for arrival: Athlete, at club: Int, context: String,
                                grade: (Athlete) -> Int) -> SigningDepth? {
        let depth = clubs[club].depth(at: arrival.position)
        guard let current = depth.firstIndex(where: { $0.id == arrival.id }) else { return nil }
        let player = depth[current]
        let position = player.position.rawValue
        let health = player.weeksOut > 0 ? " · Out \(player.weeksOut) wk" : ""
        let slot = "Current depth · \(position)\(current + 1)" + health
        guard player.weeksOut == 0, let target = clubs[club].preferredNewcomerRank(for: player, aheadOf: depth[..<current], grade: grade) else {
            return SigningDepth(current: slot, placement: nil)
        }
        let incumbent = depth[target]
        let title = "Move to \(position)\(target + 1) ahead of \(incumbent.name)"
        let priorOrder = depth[target...current].map { String($0.id) }.joined(separator: ",")
        let key = "\(id)/\(club)/\(context)/\(target)/\(priorOrder)"
        return SigningDepth(current: slot, placement: .init(action: title, key: key, rank: target))
    }

    mutating func placeSigning(_ playerID: Int, placementKey: String) throws {
        guard let club = userClub, let placement = signingDepth(for: playerID)?.placement,
              placement.key == placementKey else { throw DealError.notEligible }
        moveOnDepthChart(playerID, to: placement.rank, for: club)
    }
}
