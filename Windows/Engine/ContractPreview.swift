import Foundation

func agentView(_ player: Athlete, value: Valuation, includePractice: Bool = false) -> String {
    var lines = ["Agent priority · " + value.agentFocus(for: player), "Projected job · " + value.job]
    if let room = value.receiving {
        lines.append("Projected QB · " + room.quarterbacks)
        if includePractice {
            lines.append(room.work + " · " + room.practice)
            lines.append(ReceivingOutlook.method)
        }
    }
    return lines.joined(separator: "\n")
}

func contractPreview(_ game: Career, playerID: Int, extending: Bool, deal: Deal, releasing: Int? = nil) throws -> Page {
    guard let id = game.userClub, let ledger = game.market else { throw DealError.notEligible }
    let pool = extending ? game.clubs[id].players : ledger.freeAgents
    guard let player = pool.first(where: { $0.id == playerID }) else { throw DealError.notEligible }
    let outlook = try game.contractOutlook(for: player, club: id, deal: deal, extending: extending, releasing: releasing)
    var page = Page(screen: "Contract preview", title: player.name, subtitle: "",
                    columns: ["Season", "Cap charge", "Room after deal", "Owed if cut afterward"])
    let over = outlook.seasons.filter { $0.room < 0 }.map { String($0.year) }
    page.rows = outlook.seasons.map { season in
        let year = String(season.year)
        return Entry(key: year, cells: [year, contractDollars(season.salary), season.roomLabel, contractDollars(season.guaranteeAfterSeason)], detail: "")
    }
    page.subtitle = over.isEmpty ? "These terms fit the club's signing budget in every season." :
        "The offer exceeds the club's signing budget in " + over.joined(separator: ", ") + "."
    if outlook.needsRosterSpot { page.subtitle += " Choose a player to release if the offer wins." }
    page.context = agentView(player, value: game.evaluation(of: player, for: id, releasing: releasing, extensionMarket: extending ? game.market : nil), includePractice: true)
    return page
}
