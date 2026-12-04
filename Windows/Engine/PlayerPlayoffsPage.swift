import Foundation

func playerPlayoffsPage(_ game: Career, room: String) -> Page {
    let parts = room.components(separatedBy: "/from/")
    let path = parts[0].components(separatedBy: "/")
    let origin = parts.count == 2 ? parts[1] : "Roster"
    guard path.count >= 3, let id = Int(path[1]),
          let athlete = game.currentPersonnel()[id]?.player ?? game.retirees?.last(where: { $0.id == id })?.athlete else {
        return Page(screen: room, title: "Playoff statistics", subtitle: "Player file unavailable.")
    }
    let season = Int(path[2]), suffix = "/from/" + origin
    let base = "Player playoffs/\(id)/\(path[2])"
    let heading = season.map { "\($0) playoffs" } ?? "Career playoffs"
    let back = Choice("navigate", "Back to playoff record", option: base + suffix)
    if path.last == "seasons" {
        var page = Page(screen: room, title: "Choose period", subtitle: athlete.name, columns: ["Playoffs"])
        page.actions = [back]
        page.rows = ([("career", "Career playoffs")] + game.playedPlayoffYears.map { (String($0), "\($0) playoffs") }).map { key, label in
            Entry(key: key, cells: [label], detail: label,
                  actions: [Choice("navigate", "Open record", option: "Player playoffs/\(id)/\(key)" + suffix)])
        }
        return page
    }
    let record = game.playoffRecord(for: id, season: season)
    let position = record.games.first?.player.position ?? athlete.position
    if path.count == 4 {
        let row = Int(path[3]).flatMap { key in record.games.first { $0.id == key } }
        let line = row?.player.line ?? record.total
        let role = row?.player.position ?? position
        var page = Page(screen: room, title: athlete.name, subtitle: row.map {
            "\($0.year) · \(game.weekName(for: $0.week)) · \(game.clubs[$0.club].name) · \($0.result(in: game))"
        } ?? "\(heading) · \(record.appearanceCount)", columns: ["Statistic"])
        page.actions = [back]
        let facts = [line.headline(at: role)] + line.supportingFacts(at: role)
        page.rows = facts.enumerated().map { index, fact in Entry(key: String(index), cells: [fact], detail: fact) }
        return page
    }
    var page = Page(screen: room, title: athlete.name,
        subtitle: [heading, record.appearanceCount, record.coverage].compactMap { $0 }.joined(separator: " · "),
        columns: ["Round", "Result", "Player line"])
    var playerFile = Choice("focus", "Back to player file", option: origin)
    playerFile.focusKey = String(id)
    page.actions = [playerFile, Choice("navigate", "Period", option: base + "/seasons" + suffix)]
    if !record.games.isEmpty {
        let total = record.total.headline(at: position)
        page.rows.append(Entry(key: "totals", cells: [heading, record.appearanceCount, total], detail: total,
            actions: [Choice("navigate", "Playoff totals", option: base + "/totals" + suffix)]))
    }
    for row in record.games {
        let headline = row.player.line.headline(at: row.player.position ?? position)
        page.rows.append(Entry(key: String(row.id), cells: ["\(row.year) · \(game.weekName(for: row.week))", row.result(in: game), headline],
            detail: game.clubs[row.club].name + "\n" + headline,
            actions: [Choice("navigate", "Open game line", option: base + "/\(row.id)" + suffix)]))
    }
    return page
}
