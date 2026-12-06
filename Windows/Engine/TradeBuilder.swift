import Foundation

struct DesktopTradeBuilder {
    let careerID: UUID
    let phase: LeaguePhase?
    var proposal: TradeProposal
    var fromDraftBoard = false

    init(game: Career, buyer: Int, seller: Int) {
        careerID = game.id
        phase = game.market?.phase
        proposal = TradeProposal(id: 0, buyer: buyer, seller: seller, offered: TradeAssets(), wanted: TradeAssets(), year: game.year, week: game.week)
    }

    func matches(_ game: Career, buyer: Int, seller: Int) -> Bool {
        careerID == game.id && phase == game.market?.phase && proposal.year == game.year && proposal.week == game.week &&
            proposal.buyer == buyer && proposal.seller == seller
    }

    mutating func choose(_ key: String, included: Bool, game: Career) throws {
        let fields = key.split(separator: "/")
        guard fields.count == 3, let owner = Int(fields[0]), let id = Int(fields[2]),
              owner == proposal.buyer || owner == proposal.seller else { throw TradeError.ownership }
        var assets = owner == proposal.buyer ? proposal.offered : proposal.wanted
        switch fields[1] {
        case "player":
            guard game.clubs[owner].players.contains(where: { $0.id == id }), (game.market?.contracts[id]?.years ?? 0) > 0 else { throw TradeError.ownership }
            assets.players.removeAll { $0 == id }
            if included { assets.players.append(id) }
        case "pick":
            guard game.availablePicks(owner).contains(where: { $0.id == id }) else { throw TradeError.ownership }
            assets.picks.removeAll { $0 == id }
            if included { assets.picks.append(id) }
        default: throw TradeError.ownership
        }
        if owner == proposal.buyer { proposal.offered = assets } else { proposal.wanted = assets }
    }

    private func picksToDisplay(owner: Int, game: Career) -> [PickRight] {
        let owned = game.availablePicks(owner)
        guard fromDraftBoard, owner == proposal.seller, let draft = game.draft, let clock = draft.onClock else {
            return owned.sorted { ($0.year, $0.round, $0.original) < ($1.year, $1.round, $1.original) }
        }
        let slots = Dictionary(uniqueKeysWithValues: draft.order.enumerated().map { ($0.element.id, $0.offset) })
        let sorted = owned.sorted {
            ($0.year, $0.round, slots[$0.id] ?? $0.original) < ($1.year, $1.round, slots[$1.id] ?? $1.original)
        }
        let next = sorted.first { $0.year == clock.year }
        let future = sorted.filter { $0.year > clock.year }.min {
            ($0.year, abs($0.round - clock.round), $0.round, $0.original)
                < ($1.year, abs($1.round - clock.round), $1.round, $1.original)
        }
        let first = [next, future].compactMap { $0 }
        let promoted = Set(first.map(\.id))
        return first + sorted.filter { !promoted.contains($0.id) }
    }

    func page(in game: Career) -> Page {
        var page = desktopPage(game, "Trade calls")
        page.screen = "Trade/\(proposal.seller)"
        page.identity = ClubIdentity.all[proposal.seller]
        page.title = "Trade with \(game.clubs[proposal.seller].name)"
        page.columns = ["Asset", "Club", "In proposal", "Value"]
        page.rows = []
        page.actions = [fromDraftBoard ? Choice("navigate", "Back to trade partners", option: "Draft trade")
                                      : Choice("navigate", "Back to trade calls", option: "Trade calls")]
        if fromDraftBoard, let pins = game.draft?.availableTradePins(for: proposal.buyer), !pins.isEmpty {
            page.actions.append(Choice("navigate", "Pinned prospects (\(pins.count))", option: "Draft trade pins/\(proposal.seller)"))
        }
        var summaries: [String] = []
        let slots = game.tradeArrivalSlots(proposal, for: proposal.buyer)
        let partner = game.clubs[proposal.seller].name
        for owner in [proposal.buyer, proposal.seller] {
            let club = game.clubs[owner], assets = owner == proposal.buyer ? proposal.offered : proposal.wanted
            let side = owner == proposal.buyer ? "Send" : "Receive"
            var names: [String] = []
            func row(_ kind: String, _ id: Int, _ label: String, _ detail: String, value: Int?, selected: Bool) -> Entry {
                if selected {
                    let slot = kind == "player" ? slots[id] : nil
                    names.append(label + (slot.map { " (enters at \($0))" } ?? "") + (value.map { " · \($0.formatted())" } ?? ""))
                }
                let opinion = value.map { "Value to \(partner) · \($0.formatted())\n\n" } ?? ""
                return Entry(key: "\(owner)/\(kind)/\(id)", cells: [label,club.name,selected ? side : "No",value?.formatted() ?? "n/a"], detail: opinion + detail,
                             actions: [Choice(selected ? "removeTradeAsset" : "addTradeAsset", selected ? "Remove from proposal" : "Add to proposal")], clubID: owner)
            }
            var pickRows: [Entry] = []
            for pick in picksToDisplay(owner: owner, game: game) {
                let original = game.clubs[pick.original].name
                let detail = ["Original club · " + original, game.knownDraftSlot(pick)?.terms].compactMap { $0 }.joined(separator: "\n")
                pickRows.append(row("pick", pick.id, game.pickLabel(pick) + " · " + original,
                                     detail, value: game.tradeValue(ofPick: pick, in: proposal), selected: assets.picks.contains(pick.id)))
            }
            if fromDraftBoard && owner == proposal.seller { page.rows.insert(contentsOf: pickRows, at: 0) }
            else { page.rows += pickRows }
            for player in club.players {
                guard let deal = game.market?.contracts[player.id], deal.years > 0 else { continue }
                let grade = game.displayedProGrade(player, observer: proposal.buyer)
                let agreed = game.market?.extensions[player.id].map { "\n" + $0.tradeExtensionLabel } ?? ""
                let detail = "\(player.position.rawValue) · Age \(player.age) · \(grade.label) \(grade.grade)\n\n\(offerText(deal))" + agreed
                page.rows.append(row("player", player.id, game.nameWithOverall(player, observer: proposal.buyer), detail,
                                     value: game.tradeValue(ofPlayer: player.id, from: owner, for: proposal.seller),
                                     selected: assets.players.contains(player.id)))
            }
            summaries.append(side + " · " + (names.isEmpty ? "Choose assets" : names.joined(separator: ", ")))
        }
        page.subtitle = summaries.joined(separator: "   /   ")
        if !proposal.offered.empty && !proposal.wanted.empty {
            do {
                let review = try game.assess(proposal)
                let impact = game.tradeImpact(proposal, for: proposal.buyer)
                let quote = game.tradeQuote(proposal)
                let price = quote?.price
                let books = game.tradeBooks(proposal).map { side in
                    "\(game.clubs[side.club].name) · \(side.season) cap room \(money(side.roomBefore)) → \(money(side.roomAfter)) · roster \(side.rosterBefore) → \(side.rosterAfter) of \(side.rosterLimit)"
                }
                let prices = price.map { ["Value to \(partner)\n" + $0.rows.map { "\($0.label) · \($0.value.formatted())" }.joined(separator: "\n")] } ?? []
                page.rows.insert(Entry(key: "response", cells: ["Front office response",partner,review.acceptable ? "Agreed" : "Declined",
                                                                  price?.rows.last.map { "\($0.label) \($0.value.formatted())" } ?? "n/a"],
                                       detail: ([review.reason] + prices + summaries + books + impact).joined(separator: "\n\n"), clubID: proposal.seller), at: 0)
                let wait = game.draftWaitAfterTrade(proposal, for: proposal.buyer)
                page.subtitle = (review.acceptable ? wait ?? review.reason : review.reason) + "\n" + page.subtitle
                if review.acceptable {
                    let terms = [wait].compactMap { $0 } + summaries
                    page.actions.insert(Choice("completeProposal", "Complete trade", confirm: terms.joined(separator: "\n") + "\n\nComplete this trade?"), at: 0)
                } else if game.counteroffer(to: proposal) != nil {
                    page.actions.insert(Choice("tradeCounter", "Review counteroffer"), at: 0)
                }
            } catch { page.subtitle = error.localizedDescription + "\n" + page.subtitle }
        }
        // The club names what would close the deal from either side of an unfinished proposal (#464).
        if !proposal.offered.empty || !proposal.wanted.empty, !page.actions.contains(where: { $0.code == "completeProposal" }) {
            page.actions.insert(Choice("tradeAsk", "What would it take?"), at: 0)
        }
        return page
    }

    func pinnedProspects(in game: Career) -> Page {
        let buyer = proposal.buyer
        guard fromDraftBoard, game.userClub == buyer, let draft = game.draft,
              draft.onClock?.owner == buyer else { return desktopPage(game, "Scouting") }
        var page = desktopPage(game, "Draft trade")
        page.screen = "Draft trade pins/\(proposal.seller)"
        page.title = "Pinned prospects"
        page.subtitle = "Offer with " + game.clubs[proposal.seller].name
        page.columns = ["Prospect", "Board role"]
        page.actions = [Choice("navigate", "Back to offer", option: "Trade/\(proposal.seller)")]
        page.rows = draft.availableTradePins(for: buyer).map { prospect in
            let role = prospect.evaluationRole(in: game.clubs[buyer].plan)
            let brief = prospect.scoutingBrief(for: role, observer: buyer)
            let estimate = prospect.scoutingEstimate(observer: buyer, role: role)
            let ratings = prospect.individualRatings(observer: buyer).map {
                "\($0.label) · \($0.originalEstimate ?? "Unscouted")"
            }
            return Entry(key: String(prospect.id), cells: [prospect.marketLine(observer: buyer).text, role.name],
                         detail: "\(brief.takeaway)\n\(estimate.confidence) · \(estimate.low)–\(estimate.high)", additionalStats: ratings)
        }
        return page
    }
}
