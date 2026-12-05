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
            detail: ([depth?.current].compactMap { $0 } + entry.report(clubs: career.clubs, showBid: ours)).joined(separator: "\n\n"), actions: actions,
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
    if !offers.isEmpty { page.actions.append(Choice("resolve", "Resolve bidding round")) }
    else { page.subtitle = "You have no pending offers." }
    page.actions.append(Choice("navigate", "Browse free agents", option: "Free agents"))
    return page
}
