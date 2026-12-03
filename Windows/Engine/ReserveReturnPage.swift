import Foundation

func injuryReturnPage(_ game: Career, club: GameClub, route: String) -> Page {
    let parts = route.split(separator: "/")
    var page = Page(screen: route, title: "Return from IR", subtitle: "This player is no longer awaiting a return.")
    page.actions = [Choice("navigate", "Back to reserves", option: "Reserves")]
    guard parts.count >= 2, let id = Int(parts[1]), let review = game.injuryReturn(for: id, club: club.id) else { return page }
    let player = review.player
    page.title = "\(game.nameWithUnbrokenOverall(player, observer: club.id)) · Return from IR"
    let prior = review.priorRank.map { "Previously \(player.position.rawValue)\($0)" }
    page.subtitle = (["Medically cleared", "\(review.active)/\(review.limit) active", prior].compactMap { $0 }).joined(separator: " · ")
    if !review.currentDepth.isEmpty { page.subtitle += "\nCurrent depth · " + review.currentDepth }
    guard review.full else {
        let title = review.openSlot.map { "Activate \(player.name) at \($0)" } ?? "Activate \(player.name)"
        page.actions.insert(Choice("activate", title, option: String(id)), at: 0)
        return page
    }
    let same = review.options.filter { $0.release.player.position == player.position }
    let all = parts.last == "all" || same.isEmpty
    page.columns = ["Release", "Depth", "Guaranteed", "Room after"]
    if !same.isEmpty {
        page.actions.insert(Choice("navigate", all ? "\(player.position.rawValue) only" : "All positions",
                                   option: "IR return/\(id)" + (all ? "" : "/all")), at: 0)
    }
    page.rows = (all ? review.options : same).map { exit in
        let outgoing = exit.release.player
        let name = "\(outgoing.name) · \(exit.release.overall)"
        let title = "Release \(name) and activate \(player.name)"
        let resulting = "\(game.inlineNameWithOverall(player, observer: club.id)) returns at \(exit.returnSlot)"
        let moneyLine = "Retained guarantee · \(contractDollars(exit.guarantee))\nCap room after · \(contractDollars(exit.roomAfter))"
        let depth = "Depth after · \(exit.depthAfter)"
        let detail = [resulting, depth, moneyLine].joined(separator: "\n")
        let action = Choice("returnFromIR", "Release and activate", option: String(id), confirm: "\(title)?\n\(detail)")
        return Entry(key: String(exit.id), cells: [name, "\(outgoing.position.rawValue)\(exit.release.rank)",
                                                  contractDollars(exit.guarantee), contractDollars(exit.roomAfter)],
                     detail: detail, actions: exit.roomAfter >= 0 ? [action] : [])
    }
    return page
}
