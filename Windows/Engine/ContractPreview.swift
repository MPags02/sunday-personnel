import Foundation

func agentView(_ player: Athlete, value: Valuation, in game: Career, observer: Int,
               receivingJob: (role: String, offense: String)? = nil) -> String {
    var lines = ["Agent priority · " + value.agentFocus(for: player), "Projected job · " + value.job]
    if let preference = game.coachPreferenceLine(value, observer: observer) { lines.append(preference) }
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

    init(summary: String, canSubmit: Bool) {
        self.summary = summary
        self.canSubmit = canSubmit
    }

    init(_ outlook: ContractOutlook) {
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
        summary = lines.joined(separator: "\n")
        canSubmit = outlook.fitsCap && !outlook.needsRosterSpot
    }
}

func restructurePreview(_ game: Career, playerID: Int, amount: Int) throws -> Page {
    let quote = try game.restructureQuote(for: playerID, amount: amount)
    let name = game.userClub.flatMap { game.clubs[$0].players.first(where: { $0.id == playerID })?.name }
    let terms = "Bonus paid now · \(contractDollars(quote.bonus))\nCap room created · \(contractDollars(quote.roomCreated))"
    let guarantee = "Newly guaranteed pay · \(contractDollars(quote.newGuarantee))"
    let response = quote.accepted ? "The player agrees to these terms." : "The player declined this amount."
    var page = Page(screen: "Restructure preview", title: name ?? "Contract", subtitle: response,
                    columns: ["Season", "Cap charge", "Club cap room", "Dead cap if released"])
    page.context = "\(terms)\n\(guarantee)\n\(response)"
    let short = quote.seasons.first(where: { $0.room < 0 })
        .map { "\n\($0.year) cap room short by \(contractDollars(-$0.room))." } ?? ""
    page.offerCheck = OfferCheck(summary: "\(terms)\n\(response)\(short)", canSubmit: quote.accepted && quote.fitsCap)
    page.rows = quote.seasons.map { season in
        let year = String(season.year)
        let room = season.room < 0 ? "Short " + contractDollars(-season.room) : contractDollars(season.room)
        return Entry(key: year, cells: [year, contractDollars(season.capCharge), room, contractDollars(season.deadIfReleased)], detail: "")
    }
    return page
}

func contractPreview(_ game: Career, playerID: Int, extending: Bool, deal: Deal, releasing: Int? = nil) throws -> Page {
    guard let id = game.userClub, let ledger = game.market else { throw DealError.notEligible }
    let pool = extending ? game.clubs[id].players : ledger.freeAgents
    guard let player = pool.first(where: { $0.id == playerID }) else { throw DealError.notEligible }
    let outlook = try game.contractOutlook(for: player, club: id, deal: deal, extending: extending, releasing: releasing)
    var page = Page(screen: "Contract preview", title: player.name, subtitle: "",
                    columns: ["Season", "Cap charge", "Room after deal", "Owed if cut afterward"])
    page.offerCheck = OfferCheck(outlook)
    let over = outlook.seasons.filter { $0.room < 0 }.map { String($0.year) }
    page.rows = outlook.seasons.map { season in
        let year = String(season.year)
        return Entry(key: year, cells: [year, contractDollars(season.salary), season.roomLabel, contractDollars(season.guaranteeAfterSeason)], detail: "")
    }
    page.subtitle = over.isEmpty ? "These terms fit the club's signing budget in every season." :
        "The offer exceeds the club's signing budget in " + over.joined(separator: ", ") + "."
    if outlook.needsRosterSpot { page.subtitle += " Choose a player to release if the offer wins." }
    page.context = agentView(player, value: game.scoutedContractValue(of: player, for: id, releasing: releasing, extensionMarket: extending ? game.market : nil),
                             in: game, observer: id, receivingJob: game.receivingJob(for: player.position, at: id))
    return page
}
