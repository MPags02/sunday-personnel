import Foundation

/// The assets a "Shop/..." screen is shopping: "Shop/player/<id>" or "Shop/pick/<id>", with an optional position
/// the GM wants back as a last field.
struct DesktopShopRequest {
    let assets: TradeAssets
    let position: Position?
    let route: String

    init?(_ screen: String, in game: Career) {
        let fields = screen.split(separator: "/").map(String.init)
        guard fields.count >= 3, fields[0] == "Shop", let id = Int(fields[2]), let club = game.userClub else { return nil }
        switch fields[1] {
        case "player":
            guard game.clubs[club].players.contains(where: { $0.id == id }) else { return nil }
            assets = TradeAssets(players: [id])
        case "pick":
            guard game.availablePicks(club).contains(where: { $0.id == id }) else { return nil }
            assets = TradeAssets(picks: [id])
        default: return nil
        }
        position = fields.count > 3 ? Position(rawValue: fields[3]) : nil
        route = fields.prefix(3).joined(separator: "/")
    }
}

private func tradeAssetList(_ assets: TradeAssets, owner: Int, observer: Int, in game: Career) -> String {
    // Position, name, overall, age and contract for each player, so no offer needs a player card to be read.
    let names = game.clubs[owner].players.filter { assets.players.contains($0.id) }.map { player -> String in
        let deal = game.market?.contracts[player.id]
        let years = (deal?.years ?? 0) + (game.market?.extensions[player.id]?.years ?? 0)
        return game.marketLine(for: player, observer: observer).text + " · Age \(player.age)"
            + (deal.map { " · \(money($0.current)) · \(years) yr" } ?? "")
    }
    let picks = game.availablePicks(owner).filter { assets.picks.contains($0.id) }.map(game.tradeOfferPickLabel)
    return (names + picks).joined(separator: ", ")
}

/// Every club's best return for one of the GM's players or picks, best first, then the clubs that passed (#464).
func shopOffersPage(_ game: Career, _ club: GameClub, screen: String) -> Page {
    guard game.tradeWindowOpen, let request = DesktopShopRequest(screen, in: game) else { return desktopPage(game, "Trade calls") }
    let shopped = tradeAssetList(request.assets, owner: club.id, observer: club.id, in: game)
    let replies = game.tradeOffers(for: request.assets, wanting: request.position)
    let asking = request.position.map { "a \($0.rawValue), plus picks" } ?? "draft picks"
    var page = Page(screen: screen, title: "Offers for " + shopped,
                    subtitle: "\(replies.offers.count) \(replies.offers.count == 1 ? "club" : "clubs") would deal for \(asking). Each offer would be signed as shown.",
                    columns: ["Offer", "Club", "Value to you"])
    page.actions = [Choice("navigate", "Back to trade calls", option: "Trade calls")]
    if request.position != nil { page.actions.append(Choice("navigate", "Ask for draft picks", option: request.route)) }
    for position in Position.allCases where position != request.position {
        page.actions.append(Choice("navigate", "Ask for a \(position.rawValue)", option: request.route + "/" + position.rawValue))
    }
    for offer in replies.offers {
        let back = tradeAssetList(offer.proposal.wanted, owner: offer.club, observer: club.id, in: game)
        let books = game.tradeBooks(offer.proposal).map { side in
            "\(game.clubs[side.club].name) · \(side.season) cap room \(money(side.roomBefore)) → \(money(side.roomAfter)) · roster \(side.rosterBefore) → \(side.rosterAfter) of \(side.rosterLimit)"
        }
        let detail = ["Receive · \(back)", "Send · \(shopped)",
                      "Value to you · \(offer.returnValue.formatted()) (about \(game.pickTerms(offer.returnValue)))",
                      "\(game.clubs[offer.club].name) values your side at \(offer.theirValue.formatted())."] + books
            + ((game.tradeRoomReleases(offer.proposal) ?? []).isEmpty ? [] : ["\(game.clubs[offer.club].name) waives "
                + (game.tradeRoomReleases(offer.proposal) ?? []).map { "\($0.position.rawValue) \($0.name)" }.joined(separator: ", ") + " to make room."])
        page.rows.append(Entry(key: String(offer.club), cells: [back, game.clubs[offer.club].name, offer.returnValue.formatted()],
                               detail: detail.joined(separator: "\n\n"),
                               actions: [Choice("tradeOffer", "Open this offer")], clubID: offer.club))
    }
    for pass in replies.passes {
        page.rows.append(Entry(key: "pass-\(pass.club)", cells: ["No offer · " + pass.reason, game.clubs[pass.club].name, "n/a"],
                               detail: pass.reason, clubID: pass.club))
    }
    return page
}

/// Every rival player under contract with his club's asking price, by position and then the staff's read (#464).
func tradeFinderPage(_ game: Career, _ club: GameClub) -> Page {
    var page = Page(screen: "Trade finder", title: "Find a player",
                    subtitle: game.tradeWindowOpen
                        ? "Rival players under contract, by position and your staff's read. The asking price is the club's own, in trade value. Search by position, club or name."
                        : "The trade window is closed.",
                    columns: ["Player", "Club", "Contract", "Asking price"])
    page.actions = [Choice("navigate", "Back to trade calls", option: "Trade calls")]
    guard game.tradeWindowOpen else { return page }
    for position in Position.allCases {
        var targets: [(target: TradeTarget, read: Int)] = []
        for target in game.tradeTargets(at: position) {
            targets.append((target: target, read: game.staffGrade(of: target.player, for: club.id)))
        }
        targets.sort { first, second in
            if first.read != second.read { return first.read > second.read }
            return first.target.id < second.target.id
        }
        for (target, _) in targets {
            let player = target.player
            let grade = game.displayedProGrade(player, observer: club.id)
            let pick = game.pickTerms(target.asking)
            let status = target.availability
            let contract = game.market?.contracts[player.id].map(offerText) ?? ""
            let detail = ["\(position.rawValue) · Age \(player.age) · \(grade.label) \(grade.grade)", contract,
                          status == .notForSale ? "Not for sale · \(game.clubs[target.club].name) will not trade its starting quarterback."
                              : "Asking price · \(target.asking.formatted()) (about \(pick))"
                              + (status == .forSale ? "\n\(game.clubs[target.club].name) has put him up for sale and asks less than its full value." : "")
                              + (status == .core ? "\n\(game.clubs[target.club].name) builds around him and asks a premium over its value." : ""),
                          "Build an offer, then ask what it would take."]
            page.rows.append(Entry(key: String(player.id),
                                   cells: ["\(position.rawValue) · " + game.nameWithOverall(player, observer: club.id), game.clubs[target.club].name,
                                           "Age \(player.age) · \(money(target.capHit)) · \(target.years) yr"
                                               + (status == .available ? "" : " · " + status.rawValue),
                                           status == .notForSale ? "Not for sale" : "\(target.asking.formatted()) · \(game.pickEquivalent(target.asking))"],
                                   detail: detail.joined(separator: "\n\n"),
                                   actions: [Choice("tradeTarget", "Build offer for player", option: String(target.club))], clubID: target.club))
        }
    }
    return page
}
