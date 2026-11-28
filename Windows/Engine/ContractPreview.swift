import Foundation

private func dollars(_ thousands: Int) -> String {
    let amount = (Decimal(thousands) * 1000).formatted(.number.locale(Locale(identifier: "en_US")))
    return "$" + amount
}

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
    guard let id = game.userClub, var ledger = game.market else { throw DealError.notEligible }
    let club = game.clubs[id]
    let player: Athlete
    var offset = 0
    if extending {
        guard let own = club.players.first(where: { $0.id == playerID }), let existing = ledger.contracts[playerID],
              ledger.canExtend(playerID) else { throw DealError.notEligible }
        player = own
        if ledger.phase == .retention && ledger.taggedPlayers?[id] == playerID { ledger.contracts[playerID] = nil }
        else { offset = existing.years }
    } else {
        guard let available = ledger.freeAgents.first(where: { $0.id == playerID }) else { throw DealError.notEligible }
        player = available
    }
    let start = game.year + (ledger.phase == .season || ledger.phase == .review ? 0 : 1) + offset
    var page = Page(screen: "Contract preview", title: player.name, subtitle: "",
                    columns: ["Season", "Cap charge", "Room after deal", "Owed if cut afterward"])
    var over: [String] = []
    var unpaid = deal.guaranteed
    var afterRelease: [Int]?
    if !extending, let releasing {
        let opening = try game.signingOpening(in: ledger, club: club, for: player, releasing: releasing)
        afterRelease = game.offerRoom(in: ledger, opening: opening, position: player.position, years: deal.years)
    }
    for (index, salary) in deal.salaries.enumerated() {
        let year = String(start + index)
        let remaining = (afterRelease?[index] ?? game.signingRoom(ledger, club: club, signing: player.position, offset: offset + index)) - salary
        let room = remaining < 0 ? "Short " + dollars(-remaining) : dollars(remaining)
        if remaining < 0 { over.append(year) }
        unpaid = max(0, unpaid - salary)
        page.rows.append(Entry(key: year, cells: [year, dollars(salary), room, dollars(unpaid)], detail: ""))
    }
    page.subtitle = over.isEmpty ? "These terms fit the club's signing budget in every season." :
        "The offer exceeds the club's signing budget in " + over.joined(separator: ", ") + "."
    page.context = agentView(player, value: game.evaluation(of: player, for: id, releasing: releasing, extensionMarket: extending ? game.market : nil), includePractice: true)
    return page
}
