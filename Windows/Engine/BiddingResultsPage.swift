import Foundation

func biddingResultsPage(_ career: Career, _ club: GameClub, _ round: SpringBiddingRound) -> Page {
    let ours = round.managedClub == club.id
    let current = ours && round.hasCurrentActions(in: career)
    var page = Page(screen: "Bidding results", title: round.title, subtitle: round.summary,
                    columns: ["Player", "Pos", "Result", "Bidders", "Annual pay"])
    page.actions = [Choice("navigate", "Back to free agents", option: "Free agents")]
    page.rows = round.entries.compactMap { entry in
        guard entry.signing != nil || ours else { return nil }
        let destination = entry.signing.map { career.clubs[$0.club].name }
        let outcome = ours ? entry.bid?.outcome.rawValue : nil
        let result = [outcome, destination].compactMap { $0 }.joined(separator: " · ")
        let terms = entry.signing?.terms ?? entry.bid?.terms
        let salary = terms.map { String(format: "$%.2fM", Double($0.originalAnnual) / 1_000) } ?? "None"
        var actions = entry.signing.map { [Choice("navigate", "Open signing club", option: "Club/\($0.club)")] } ?? []
        let depth = current ? career.signingDepth(for: entry.id) : nil
        if let placement = depth?.placement {
            actions.insert(Choice("placeSigning", placement.action, option: placement.key), at: 0)
        }
        if current && entry.bid?.outcome == .countered && career.agentCounter(for: entry.id, extending: false) != nil {
            actions.append(Choice("focus", "Review agent's counter", option: "Free agents"))
        }
        if current && entry.canRevisitInterest(in: career.market) {
            actions.append(Choice("focus", "Review free agent", option: "Free agents"))
        }
        return Entry(key: String(entry.id), cells: [career.nameWithOverall(entry.player, observer: club.id), entry.player.position.rawValue, result,
            entry.signing.map { String($0.reportedBidderCount) } ?? "n/a", salary],
            detail: ([depth?.current].compactMap { $0 } + entry.report(clubs: career.clubs, showBid: ours) + answerLines(career, entry, round, ours: ours)).joined(separator: "\n\n"), actions: actions,
            card: entry.card(in: career, year: round.year, observer: club.id, showBid: ours))
    }
    if page.rows.isEmpty { page.subtitle = "No players signed in this round." }
    return page
}

func pendingOffersPage(_ career: Career, _ club: GameClub, _ market: LeagueMarket) -> Page {
    var page = Page(screen: "Pending offers", title: "Pending offers",
        subtitle: "Offers settle in the order shown. A fallback is withdrawn if an earlier player at his position signs with you.",
        columns: ["Player", "Priority", "Pos", "Offer", "Annual pay"])
    let offers = market.offers.filter { $0.clubID == club.id }
    let pool = Dictionary(uniqueKeysWithValues: market.freeAgents.map { ($0.id, $0) })
    page.rows = offers.enumerated().compactMap { index, bid in
        guard let player = pool[bid.playerID] else { return nil }
        var edit = Choice.editOffer(bid)
        edit.fixedYears = career.initialRookieTerm(for: player, club: club.id)
        var actions = [edit]
        if index > 0 { actions.append(Choice("prioritize", "Make first priority")) }
        actions.append(Choice("withdraw", "Withdraw offer"))
        let salary = String(format: "$%.2fM", Double(bid.deal.originalAnnual) / 1_000)
        let kind = bid.fallbackAtPosition == true ? "Fallback" : "Firm"
        let grade = career.displayedProGrade(player, observer: club.id)
        let card = PlayerCardFace(player, career: career.id, affiliation: "Free agent", edition: "Contract offer",
            grade: grade.grade, gradeLabel: grade.label, context: salary, contextLabel: "Offered per year")
        let release = bid.releasing.map { id in club.players.first(where: { $0.id == id }).map { "Release \($0.name) if signed." } ?? "Agreed release unavailable." }
        return Entry(key: String(player.id), cells: [career.nameWithOverall(player, observer: club.id), String(index + 1), player.position.rawValue, kind, salary],
            detail: [bid.deal.marketSummary + " · " + bid.deal.shape.rawValue, release].compactMap { $0 }.joined(separator: "\n"), actions: actions, card: card)
    }
    if !offers.isEmpty { page.actions.append(Choice("resolve", market.phase == .freeAgency ? "Resolve bidding round" : "Get answers now")) }
    if !career.offerAnswers.isEmpty { page.actions.append(Choice("navigate", "Offer answers", option: "Offer answers")) }
    else { page.subtitle = "You have no pending offers." }
    page.actions.append(Choice("navigate", "Browse free agents", option: "Free agents"))
    return page
}

/// The agent's reasons for this round's answer to the GM's own bid (#468), as one block under the bidding report.
private func answerLines(_ career: Career, _ entry: SpringMarketEntry, _ round: SpringBiddingRound, ours: Bool) -> [String] {
    guard ours, entry.bid != nil, let answer = career.offerAnswer(for: entry.id),
          answer.phase == .freeAgency, answer.round == round.number, answer.leagueYear == round.year else { return [] }
    return [answer.report(clubs: career.clubs).joined(separator: "\n")]
}

/// Every answer to the GM's free agent offers this league year, newest first (#468): yes or no, then why.
func offerAnswersPage(_ career: Career, _ club: GameClub) -> Page {
    let answers = career.offerAnswers
    var page = Page(screen: "Offer answers", title: "Offer answers",
        subtitle: answers.isEmpty ? "No answers yet. Each offer to a free agent is answered here with a yes or a no and the reason."
            : "Each offer you made, newest first. Select one for the agent's figures.",
        columns: ["Player", "Pos", "Answer", "When", "Offered"])
    let pool = Set((career.market?.freeAgents ?? []).map(\.id))
    page.rows = answers.map { answer in
        var actions: [Choice] = []
        if pool.contains(answer.id) {
            var open = Choice("focus", answer.counter == nil ? "Make a new offer" : "Review agent's counter", option: "Free agents")
            open.focusKey = String(answer.id)
            actions.append(open)
        }
        if let rival = answer.signedWith, rival != club.id {
            actions.append(Choice("navigate", "Open signing club", option: "Club/\(rival)"))
        }
        let salary = OfferAnswer.money(answer.terms.originalAnnual)
        let grade = career.displayedProGrade(answer.player, observer: club.id)
        let card = PlayerCardFace(answer.player, career: career.id,
            affiliation: answer.signedWith.map { career.clubs[$0].name } ?? "Free agent", edition: "Offer answer",
            grade: grade.grade, gradeLabel: grade.label, context: salary, contextLabel: "Offered per year")
        return Entry(key: String(answer.id), cells: [career.nameWithOverall(answer.player, observer: club.id), answer.player.position.rawValue,
            answer.label, answer.when, salary + "/yr"],
            detail: (["Your offer · \(answer.terms.marketSummary)"] + answer.report(clubs: career.clubs)).joined(separator: "\n"),
            actions: actions, card: card)
    }
    page.actions = [Choice("navigate", "Browse free agents", option: "Free agents")]
    return page
}

/// "1 Yes · 2 No", for the link to the latest answers.
func offerAnswerTally(_ answers: [OfferAnswer]) -> String {
    let order: [OfferAnswer.Verdict] = [.yes, .no, .pending, .void]
    return order.compactMap { verdict -> String? in
        let count = answers.filter { $0.verdict == verdict }.count
        return count == 0 ? nil : "\(count) \(verdict.rawValue)"
    }.joined(separator: " · ")
}
