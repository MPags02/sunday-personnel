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

    func page(in game: Career) -> Page {
        var page = desktopPage(game, "Trade calls")
        page.screen = "Trade/\(proposal.seller)"
        page.identity = ClubIdentity.all[proposal.seller]
        page.title = "Trade with \(game.clubs[proposal.seller].name)"
        page.columns = ["Asset", "Club", "In proposal"]
        page.rows = []
        page.actions = [fromDraftBoard ? Choice("navigate", "Back to trade partners", option: "Draft trade")
                                      : Choice("navigate", "Back to trade calls", option: "Trade calls")]
        var summaries: [String] = []
        for owner in [proposal.buyer, proposal.seller] {
            let club = game.clubs[owner], assets = owner == proposal.buyer ? proposal.offered : proposal.wanted
            let side = owner == proposal.buyer ? "Send" : "Receive"
            var names: [String] = []
            func row(_ kind: String, _ id: Int, _ label: String, _ detail: String, selected: Bool) -> Entry {
                if selected { names.append(label) }
                return Entry(key: "\(owner)/\(kind)/\(id)", cells: [label,club.name,selected ? side : "—"], detail: detail,
                             actions: [Choice(selected ? "removeTradeAsset" : "addTradeAsset", selected ? "Remove from proposal" : "Add to proposal")], clubID: owner)
            }
            for pick in game.availablePicks(owner).sorted(by: { ($0.year,$0.round,$0.original) < ($1.year,$1.round,$1.original) }) {
                let original = game.clubs[pick.original].name
                let detail = ["Original club · " + original, game.knownDraftSlot(pick)?.terms].compactMap { $0 }.joined(separator: "\n")
                page.rows.append(row("pick", pick.id, game.pickLabel(pick) + " · " + original,
                                     detail, selected: assets.picks.contains(pick.id)))
            }
            for player in club.players {
                guard let deal = game.market?.contracts[player.id], deal.years > 0 else { continue }
                let grade = Evaluation.grade(player, observer: proposal.buyer)
                let agreed = game.market?.extensions[player.id].map { "\n" + $0.tradeExtensionLabel } ?? ""
                let detail = "\(player.position.rawValue) · Age \(player.age) · Your staff grade \(grade)\n\n\(offerText(deal))" + agreed
                page.rows.append(row("player", player.id, player.name, detail, selected: assets.players.contains(player.id)))
            }
            summaries.append(side + " · " + (names.isEmpty ? "Choose assets" : names.joined(separator: ", ")))
        }
        page.subtitle = summaries.joined(separator: "   /   ")
        if !proposal.offered.empty && !proposal.wanted.empty {
            do {
                let review = try game.assess(proposal)
                let impact = game.tradeImpact(proposal, for: proposal.buyer)
                page.rows.insert(Entry(key: "response", cells: ["Front office response",game.clubs[proposal.seller].name,review.acceptable ? "Agreed" : "Declined"],
                                       detail: ([review.reason] + summaries + impact).joined(separator: "\n\n"), clubID: proposal.seller), at: 0)
                page.subtitle = review.reason + "\n" + page.subtitle
                if review.acceptable {
                    page.actions.insert(Choice("completeProposal", "Complete trade", confirm: summaries.joined(separator: "\n") + "\n\nComplete this trade?"), at: 0)
                } else if game.counteroffer(to: proposal) != nil {
                    page.actions.insert(Choice("tradeCounter", "Review counteroffer"), at: 0)
                }
            } catch { page.subtitle = error.localizedDescription + "\n" + page.subtitle }
        }
        return page
    }
}
