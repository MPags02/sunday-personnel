import Foundation

/// The agent's reply to one offer the GM made to a free agent (#468): yes or no, and why. Every number here is one
/// the agent used when he weighed the offer, and every reason names something the GM can already see (the player's
/// contract priorities, the projected job, the club's results). Saved with the market; older careers have none.
public struct OfferAnswer: Codable, Equatable, Identifiable {
    public enum Verdict: String, Codable {
        case yes = "Yes", no = "No", pending = "Not yet", void = "Not sent"
    }

    /// One part of what an offer is worth to the player, in thousands of dollars per year.
    public struct Factor: Codable, Equatable, Identifiable {
        public var id: String { name }
        public let name: String
        public let yours: Int
        /// The same part of the offer he signed instead, when he signed elsewhere.
        public let theirs: Int?
        /// The visible priority or job behind the number, such as "Role High".
        public let note: String?
    }

    /// One change to the GM's terms that would have met the ask with nothing else changed.
    public struct Change: Codable, Equatable, Identifiable {
        public var id: String { name }
        public let name: String
        public let from, to: String
        /// The new figure: thousands of dollars, or seasons for a change of term.
        public let amount: Int
    }

    public var id: Int { player.id }
    public let player: Athlete
    public let leagueYear, week, round: Int
    public let phase: LeaguePhase
    /// The GM's terms as offered. The answer never changes them.
    public let terms: Deal
    public internal(set) var outcome: BidOutcome
    public internal(set) var verdict: Verdict
    /// The answer in sentences, most important first.
    public internal(set) var reasons: [String]
    public internal(set) var factors: [Factor] = []
    /// What the offer was worth to him per year and what he asked for, in thousands.
    public internal(set) var worth: Int?
    public internal(set) var ask: Int?
    public internal(set) var changes: [Change] = []
    public internal(set) var counter: Deal?
    public internal(set) var signedWith: Int?
    public internal(set) var signedTerms: Deal?

    /// How far the offer fell short of the ask, in thousands per year. Nil when it met the ask.
    public var shortfall: Int? {
        guard let worth, let ask, ask > worth else { return nil }
        return ask - worth
    }

    /// What he signed for elsewhere, summed the way the GM's own offer is.
    public var rivalWorth: Int? {
        let parts = factors.compactMap(\.theirs)
        return parts.isEmpty ? nil : parts.reduce(0, +)
    }

    public var when: String { dateLabel(regularSeasonWeeks: LeagueRules.standardSeasonWeeks) }

    public func dateLabel(regularSeasonWeeks: Int) -> String {
        switch phase {
        case .season: return Career.weekName(week, regularSeasonWeeks: regularSeasonWeeks)
        case .freeAgency: return "Free agency round \(round)"
        default: return phase.rawValue
        }
    }

    /// "No · Agent countered", for a list row.
    public var label: String { outcome == .signed ? verdict.rawValue + " · Signed" : verdict.rawValue + " · " + outcome.rawValue }

    public static func money(_ thousands: Int) -> String {
        (thousands < 0 ? "-" : "") + String(format: "$%.2fM", Double(abs(thousands)) / 1_000)
    }

    /// Every line of the answer as text, for a client that shows a report instead of a table.
    public func report(clubs: [GameClub]) -> [String] {
        var lines = ["\(verdict.rawValue) · \(when)"] + reasons
        if !factors.isEmpty {
            let rival = signedWith.flatMap { clubs.indices.contains($0) ? clubs[$0].name : nil }
            lines.append("What the offer was worth to him per year" + (rival.map { " (yours, then \($0))" } ?? ""))
            for factor in factors {
                var line = "\(factor.name) · \(Self.money(factor.yours))"
                if let theirs = factor.theirs { line += " · \(Self.money(theirs))" }
                if let note = factor.note { line += " · \(note)" }
                lines.append(line)
            }
            if let worth {
                var total = "Total · \(Self.money(worth))"
                if let rivalWorth { total += " · \(Self.money(rivalWorth))" }
                lines.append(total)
            }
            if let ask { lines.append("His ask · \(Self.money(ask))") }
            if let shortfall { lines.append("Short by · \(Self.money(shortfall))") }
        }
        if !changes.isEmpty {
            lines.append("Any one of these would have met his ask")
            lines += changes.map { "\($0.name) · \($0.from) to \($0.to)" }
        }
        return lines
    }
}

public extension Career {
    /// The answers to the GM's free agent offers this league year, newest first.
    var offerAnswers: [OfferAnswer] {
        guard userClub != nil, let filed = market?.offerAnswers else { return [] }
        return filed.filter { $0.leagueYear == personnelYear }.reversed()
    }

    /// The latest answer this league year to an offer for one player.
    func offerAnswer(for playerID: Int) -> OfferAnswer? {
        offerAnswers.first { $0.id == playerID }
    }

    /// The answers that arrived with the latest settlement: this week's in season, this round's in spring.
    var latestOfferAnswers: [OfferAnswer] {
        guard let m = market, let newest = offerAnswers.first else { return [] }
        let current: Bool
        switch m.phase {
        case .season: current = newest.phase == .season && newest.week >= week - 1
        case .freeAgency: current = newest.phase == .freeAgency && newest.round >= m.round - 1
        case .camp: current = newest.phase == .camp
        default: current = false
        }
        guard current else { return [] }
        return offerAnswers.filter { $0.phase == newest.phase && $0.week == newest.week && $0.round == newest.round }
    }
}

extension LeagueMarket {
    /// Keep one answer per player, the latest, and only this league year's.
    mutating func fileOfferAnswers(_ answers: [OfferAnswer], leagueYear: Int) {
        guard !answers.isEmpty else { return }
        let replaced = Set(answers.map(\.id))
        let kept = (offerAnswers ?? []).filter { $0.leagueYear == leagueYear && !replaced.contains($0.id) }
        offerAnswers = Array((kept + answers).suffix(80))
    }
}

/// What the settlement knew about the GM's offer when the player answered.
struct OfferReview {
    let offer: MarketOffer
    var outcome: BidOutcome
    /// The GM's offer as the agent weighed it. Nil when it never reached him (cap room, roster spot).
    var bid: AssessedMarketBid?
    var value: Valuation?
    var target: Double?
    /// The offer he signed, when it was not the GM's, and whether the GM's own offer had met his ask.
    var winner: AssessedMarketBid?
    var metAsk = false
    var comparison: String?
    var interestedClub: Int?
    var counter: (terms: Deal, reason: String)?
}

extension Career {
    /// Build the answer from the agent's own arithmetic. Reads only: no draws, no changes to the offer.
    func offerAnswer(_ review: OfferReview, player: Athlete, ledger m: LeagueMarket) -> OfferAnswer {
        let offer = review.offer
        let money = OfferAnswer.money
        var answer = OfferAnswer(player: player, leagueYear: personnelYear, week: week, round: m.round, phase: m.phase,
                                 terms: offer.deal, outcome: review.outcome, verdict: .no, reasons: [])
        let levels = Dictionary(contractPriorities(of: player).levels.map { ($0.name, $0.level.label) }, uniquingKeysWith: { first, _ in first })
        func priority(_ name: String) -> String { "\(name) \(levels[name] ?? "Moderate")" }

        if let bid = review.bid, let value = review.value, let target = review.target {
            let mine = bid.appeal, theirs = review.winner?.appeal
            func part(_ name: String, _ key: KeyPath<OfferAppeal, Double>, _ note: String?) -> OfferAnswer.Factor {
                OfferAnswer.Factor(name: name, yours: Int(mine[keyPath: key].rounded()),
                                   theirs: theirs.map { Int($0[keyPath: key].rounded()) }, note: note)
            }
            answer.factors = [
                part("Pay", \.pay, nil),
                part("Guarantee", \.security, priority("Security")),
                part("Role", \.role, value.job + " · " + priority("Role")),
                part("Next contract", \.nextContract, priority("Money")),
                part("Club results", \.winning, priority("Winning")),
            ]
            if mine.loyalty != 0 || (theirs?.loyalty ?? 0) != 0 {
                answer.factors.append(part("Loyalty", \.loyalty, priority("Loyalty")))
            }
            // The table's total is the sum of its own rows, so the columns always add up on screen.
            let worth = answer.factors.reduce(0) { $0 + $1.yours }
            let ask = Int(target.rounded(.up))
            answer.worth = worth
            // Rounding each row can move the total a few thousand dollars across the ask. Keep the answer's side of it.
            answer.ask = bid.meetsAsk ? min(ask, worth) : max(ask, worth + 10)
        }

        switch review.outcome {
        case .signed:
            answer.verdict = .yes
            answer.signedWith = offer.clubID
            answer.signedTerms = offer.deal
            answer.reasons = ["He signed: \(offer.deal.marketSummary)."]
            if let worth = answer.worth, let ask = answer.ask {
                answer.reasons.append("Your offer was worth \(money(worth)) a year to him against an ask of \(money(ask)).")
            }
            if let comparison = review.comparison { answer.reasons.append(comparison) }
        case .elsewhere:
            if let winner = review.winner {
                answer.signedWith = winner.offer.clubID
                answer.signedTerms = winner.offer.deal
                answer.reasons = ["He signed with \(clubs[winner.offer.clubID].name): \(winner.offer.deal.marketSummary)."]
                if review.metAsk {
                    answer.reasons.append("Your offer met his ask, but theirs was worth more to him.")
                    if let comparison = review.comparison { answer.reasons.append(comparison) }
                } else {
                    answer.reasons += shortfallReasons(answer, review: review, player: player, priority: priority)
                }
            } else {
                answer.reasons = ["He signed with another club."]
            }
        case .declined, .countered:
            answer.reasons = shortfallReasons(answer, review: review, player: player, priority: priority)
            if let user = userClub, let value = review.value, let target = review.target {
                answer.changes = meetingChanges(for: offer.deal, player: player, club: user, value: value, target: target,
                                                cap: m.adjustedCap(for: user))
            }
            if let counter = review.counter {
                answer.counter = counter.terms
                answer.reasons.append("His agent countered: \(counter.terms.marketSummary). \(counter.reason)")
            } else if answer.changes.isEmpty {
                answer.reasons.append("No terms your cap allows reach his ask for this job.")
            }
        case .waiting:
            answer.verdict = .pending
            let next = m.phase == .freeAgency ? "next round" : "next week"
            let rival = review.interestedClub.flatMap { clubs.indices.contains($0) ? clubs[$0].name : nil } ?? "Another club"
            answer.reasons = ["Your offer meets his ask, but \(rival) has asked him about a starting job.",
                              "He is waiting to hear their terms. Offer again \(next) to stay in it."]
        case .cap:
            answer.verdict = .void
            answer.reasons = ["These terms no longer fit your cap room, so the offer never reached him."]
        case .full:
            answer.verdict = .void
            answer.reasons = ["Your roster is full, so the offer never reached him. Choose a release with the offer."]
        case .replacementUnavailable:
            answer.verdict = .void
            answer.reasons = ["The release you attached to the offer is no longer available, so the offer lapsed."]
        case .fallback:
            answer.verdict = .void
            answer.reasons = ["You signed another \(player.position.rawValue) first, so this fallback offer was withdrawn."]
        }
        return answer
    }

    /// A player who turned the GM down, or waited, and then signed with a rival later in the same settlement.
    func offerAnswer(_ answer: OfferAnswer, thenSigned signing: SigningReport) -> OfferAnswer {
        var revised = answer
        revised.outcome = .elsewhere
        revised.verdict = .no
        revised.signedWith = signing.club
        revised.signedTerms = signing.terms
        revised.reasons.insert("He then signed with \(clubs[signing.club].name): \(signing.terms.marketSummary).", at: 0)
        return revised
    }

    /// Why the offer fell short, in the agent's numbers and the player's visible priorities.
    private func shortfallReasons(_ answer: OfferAnswer, review: OfferReview, player: Athlete,
                                  priority: (String) -> String) -> [String] {
        let money = OfferAnswer.money
        guard let bid = review.bid, let value = review.value, let worth = answer.worth, let ask = answer.ask else {
            return ["Your offer fell short of his terms for this job."]
        }
        var lines = ["His ask is \(money(ask)) a year. Your offer was worth \(money(worth)) to him, \(money(ask - worth)) short."]
        let preferences = PlayerPreferences(player)
        let deal = review.offer.deal
        var drags: [(size: Double, text: String)] = []
        // What a starter's workload would add to the same offer, by the agent's own role arithmetic.
        let support = bid.appeal.receiving?.support ?? 1
        let fullRole = Double(value.estimate) * support * 0.12 * preferences.opportunity
        if value.job != "Starter workload", fullRole - bid.appeal.role >= 50 {
            drags.append((fullRole - bid.appeal.role,
                          "Role: \(value.job) here. A starter workload would add \(money(Int((fullRole - bid.appeal.role).rounded()))) (\(priority("Role")))."))
        }
        if bid.appeal.winning <= -50 {
            drags.append((-bid.appeal.winning,
                          "Club results: last season's record costs you \(money(Int((-bid.appeal.winning).rounded()))) with him (\(priority("Winning")))."))
        }
        let total = deal.salaries.reduce(0, +)
        if preferences.security >= 0.52, total > 0, deal.guaranteed * 2 < total {
            let share = Int((Double(deal.guaranteed) / Double(total) * 100).rounded())
            drags.append((bid.appeal.pay * 0.05,
                          "Guarantee: he wants guaranteed money (\(priority("Security"))). Yours covers \(share)% of the deal."))
        }
        if deal.years > 2, value.undraftedOffer == nil,
           preferences.seeksEarlyMarket(age: player.age, value: value) || value.provingYear {
            drags.append((bid.appeal.pay * 0.04,
                          "Term: he wants an early return to the market. A shorter deal is worth more to him (\(priority("Money")))."))
        }
        lines += drags.sorted { $0.size > $1.size }.prefix(3).map(\.text)
        return lines
    }

    /// Single changes to the GM's own terms that the agent would have accepted, each found with the decision he
    /// makes on a real offer. Another club can still outbid any of them.
    private func meetingChanges(for offered: Deal, player: Athlete, club: Int, value: Valuation, target: Double,
                                cap: Int) -> [OfferAnswer.Change] {
        guard value.undraftedOffer == nil, offered.developmentalPay == nil else { return [] }
        let money = OfferAnswer.money
        let annual = offered.originalAnnual, years = offered.years, guaranteed = offered.guaranteed, shape = offered.shape
        let week = regularSigningWeek
        func accepted(annual: Int, years: Int, guaranteed: Int) -> Bool {
            guard let quoted = try? Deal(annual: annual, years: years, guaranteed: guaranteed, shape: years == 1 ? .even : shape),
                  let terms = try? quoted.starting(in: week, guaranteeIsCash: true) else { return false }
            return Evaluation.appeal(of: terms, to: player, club: clubs[club], value: value) >= target
        }
        /// The smallest step count in `low...high` that passes, when the top one does. Appeal rises with each step.
        func least(_ low: Int, _ high: Int, passes: (Int) -> Bool) -> Int? {
            guard low <= high, passes(high) else { return nil }
            var low = low, high = high
            while low < high {
                let middle = (low + high) / 2
                if passes(middle) { high = middle } else { low = middle + 1 }
            }
            return low
        }
        var changes: [OfferAnswer.Change] = []
        if let step = least(annual / 50 + 1, cap / 50, passes: { accepted(annual: $0 * 50, years: years, guaranteed: guaranteed) }) {
            changes.append(.init(name: "Pay per year", from: money(annual), to: money(step * 50), amount: step * 50))
        }
        // In season the first year's guarantee is cash still to be paid, so the most he can be promised is what remains.
        let payable = (try? Deal(annual: annual, years: years, guaranteed: 0, shape: shape).starting(in: week, guaranteeIsCash: true))?
            .salaries.reduce(0, +) ?? annual * years
        if let step = least(guaranteed / 50 + 1, min(annual * years, payable) / 50,
                            passes: { accepted(annual: annual, years: years, guaranteed: $0 * 50) }) {
            changes.append(.init(name: "Total guarantee", from: money(guaranteed), to: money(step * 50), amount: step * 50))
        }
        let share = Double(guaranteed) / Double(max(1, annual * years))
        let terms = (1...5).filter { $0 != years }.sorted { abs($0 - years) < abs($1 - years) }
        if let other = terms.first(where: { accepted(annual: annual, years: $0, guaranteed: Int(Double(annual * $0) * share)) }) {
            changes.append(.init(name: "Term at the same pay", from: "\(years) yr", to: "\(other) yr", amount: other))
        }
        return changes
    }
}
