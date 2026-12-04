import Foundation

func playerGamesPage(_ game: Career, room: String) -> Page {
    let parts = room.components(separatedBy: "/from/")
    let path = parts[0].components(separatedBy: "/")
    let origin = parts.count == 2 ? parts[1] : "Roster"
    guard path.count >= 3, let id = Int(path[1]), let year = Int(path[2]),
          let player = game.currentPersonnel()[id]?.player ?? game.retirees?.last(where: { $0.id == id })?.athlete else {
        return Page(screen: room, title: "Game log", subtitle: "Player file unavailable.")
    }
    let base = "Player games/\(id)/\(year)"
    let suffix = "/from/" + origin
    var back = Choice("focus", "Back to player file", option: origin)
    back.focusKey = String(id)
    let years = Set(game.priorSeasons(id).map(\.year) + [year] + [game.latestStatSeason(for: id)?.year].compactMap { $0 }).sorted(by: >)
    if path.last == "seasons" {
        var page = Page(screen: room, title: "Choose season", subtitle: player.name, columns: ["Regular season"])
        page.actions = [Choice("navigate", "Back to game log", option: base + suffix)]
        page.rows = years.map { season in
            Entry(key: String(season), cells: [String(season)], detail: "\(season) regular season",
                  actions: [Choice("navigate", "Open game log", option: "Player games/\(id)/\(season)" + suffix)])
        }
        return page
    }
    let rows = game.appearances(for: player, season: year)
    var subtitle = game.playerGameLogHeading(for: id, season: year)
    if let coverage = game.gameLogCoverage(years: [year], games: rows) { subtitle += " · " + coverage }
    var actions = [back]
    if years.count > 1 { actions.append(Choice("navigate", "Season", option: base + "/seasons" + suffix)) }
    return individualGamesPage(game, id: id, name: player.name, rows: rows, stat: nil, subtitle: subtitle,
        actions: actions, base: base, suffix: suffix, fixture: path.count == 4 ? Int(path[3]) : nil)
}

func individualGamesPage(_ game: Career, id: Int, name: String, rows: [LeaderGameLine], stat: LeaderStat?,
                         subtitle: String, actions: [Choice], base: String, suffix: String = "", fixture: Int?) -> Page {
    let featured = Set((game.filmArchive ?? []).filter { $0.gameBook != nil }.map(\.id))
    if let fixture, let row = rows.first(where: { $0.id == fixture }) {
        let room = base + "/\(fixture)" + suffix
        var back = Choice("focus", "Back to game log", option: base + suffix)
        back.focusKey = String(fixture)
        if featured.contains(fixture) {
            let side = row.club == row.home ? "Home" : "Away"
            var page = filmArchivePage(game, room: "Archive/\(fixture)/Book/\(side)")
            page.screen = room
            page.actions.insert(back, at: 0)
            return page
        }
        var page = Page(screen: room, title: name,
            subtitle: "\(row.year) · \(game.weekName(for: row.week)) · \(game.clubs[row.club].name) · \(row.resultLabel(in: game))",
            columns: ["Statistic", "Game line"])
        page.actions = [back]
        page.rows = row.gameFacts(for: stat).map { label, value in Entry(key: label, cells: [label, value], detail: value) }
        return page
    }
    var page = Page(screen: base + suffix, title: name, subtitle: subtitle, columns: ["Game", "Result", stat?.label ?? "Game line"])
    page.actions = actions
    page.rows = rows.map { row in
        let destination = base + "/\(row.id)" + suffix
        var action = Choice("navigate", "Open game line", option: destination)
        if featured.contains(row.id) {
            action = Choice("focus", "Open player's box score", option: destination)
            action.focusKey = String(id)
        }
        let value = row.valueLabel(for: stat)
        let line = stat.flatMap { $0 == .sacksAllowed ? nil : $0.label }.map { $0 + " · " + value } ?? value
        let result = row.resultLabel(in: game)
        return Entry(key: String(row.id), cells: ["\(row.year) · \(game.weekName(for: row.week))", result, value],
            detail: line + "\n" + result, actions: [action])
    }
    return page
}
