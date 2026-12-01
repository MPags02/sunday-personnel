import Foundation

func agentView(_ player: Athlete, value: Valuation, receivingJob: (role: String, offense: String)? = nil) -> String {
    var lines = ["Agent priority · " + value.agentFocus(for: player), "Projected job · " + value.job]
    if let incumbent = value.coachPrefers { lines.append("Coach leans toward " + incumbent) }
    if let note = value.unsignedMarketNote { lines.append(note) }
    if let room = value.receiving {
        lines.append("Projected QB · " + room.quarterbacks)
        if let job = receivingJob {
            lines.append("Projected role · " + job.role)
            lines.append(job.offense + " · " + room.practice)
            lines.append(ReceivingOutlook.method)
        }
    }
    return lines.joined(separator: "\n")
}

struct OfferCheck: Encodable {
    let summary: String
    let canSubmit: Bool

    init(_ outlook: ContractOutlook, development: String? = nil) {
        var lines: [String] = []
        if let first = outlook.seasons.first {
            let remaining = first.room >= 0 ? "\(contractDollars(first.room)) signing room left" : "\(contractDollars(-first.room)) short"
            let payable = outlook.partialPaySummary ?? "\(first.year) cap charge \(contractDollars(first.salary))"
            lines.append("\(payable) · \(remaining)")
            if first.room >= 0, let later = outlook.seasons.dropFirst().first(where: { $0.room < 0 }) {
                lines.append("\(later.year) signing budget · \(contractDollars(-later.room)) short")
            }
        }
        if outlook.needsRosterSpot { lines.append("Choose a player to release if signed.") }
        if let development { lines.append(development) }
        summary = lines.joined(separator: "\n")
        canSubmit = outlook.fitsCap && !outlook.needsRosterSpot
    }
}

func contractPreview(_ game: Career, playerID: Int, extending: Bool, deal: Deal, releasing: Int? = nil) throws -> Page {
    guard let id = game.userClub, let ledger = game.market else { throw DealError.notEligible }
    let pool = extending ? game.clubs[id].players : ledger.freeAgents
    guard let player = pool.first(where: { $0.id == playerID }) else { throw DealError.notEligible }
    let outlook = try game.contractOutlook(for: player, club: id, deal: deal, extending: extending, releasing: releasing)
    var page = Page(screen: "Contract preview", title: player.name, subtitle: "",
                    columns: ["Season", "Cap charge", "Room after deal", "Owed if cut afterward"])
    let development = extending ? nil : game.springQuarterbackComparison(for: player)
    page.offerCheck = OfferCheck(outlook, development: development)
    let over = outlook.seasons.filter { $0.room < 0 }.map { String($0.year) }
    page.rows = outlook.seasons.map { season in
        let year = String(season.year)
        return Entry(key: year, cells: [year, contractDollars(season.salary), season.roomLabel, contractDollars(season.guaranteeAfterSeason)], detail: "")
    }
    page.subtitle = over.isEmpty ? "These terms fit the club's signing budget in every season." :
        "The offer exceeds the club's signing budget in " + over.joined(separator: ", ") + "."
    if outlook.needsRosterSpot { page.subtitle += " Choose a player to release if the offer wins." }
    page.context = agentView(player, value: game.scoutedContractValue(of: player, for: id, releasing: releasing, extensionMarket: extending ? game.market : nil),
                             receivingJob: game.receivingJob(for: player.position, at: id))
    return page
}
