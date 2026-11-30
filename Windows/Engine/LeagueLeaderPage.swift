import Foundation

func leagueLeaderPage(_ game: Career, room: String) -> Page {
    let path = room.components(separatedBy: "/")
    let scope = path.count > 1 ? path[1] : String(game.year)
    let year: Int? = scope == "career" ? nil : Int(scope) ?? game.year
    let stat = path.count > 2 ? LeaderStat(rawValue: path[2]) ?? .passing : .passing
    let scopeLabel = year.map(String.init) ?? "Career totals"
    let base = "Leaders/\(scope)/\(stat.rawValue)"

    if path.last == "stat" || path.last == "years" {
        let choosingStat = path.last == "stat"
        var page = Page(screen: room, title: choosingStat ? "Choose statistic" : "Choose season",
                        subtitle: choosingStat ? scopeLabel : stat.label, columns: [choosingStat ? "Statistic" : "Season"])
        page.actions = [Choice("navigate", "Back to leaders", option: base)]
        let choices = choosingStat ? LeaderStat.allCases.map { ($0.label, "Leaders/\(scope)/\($0.rawValue)") }
            : ([("Career totals", "Leaders/career/\(stat.rawValue)")] + Set(game.history.map(\.year) + [game.year]).sorted(by: >).map {
                (String($0), "Leaders/\($0)/\(stat.rawValue)")
            })
        page.rows = choices.map { label, destination in
            Entry(key: destination, cells: [label], detail: label, actions: [Choice("navigate", "Show leaders", option: destination)])
        }
        return page
    }

    let leaders = game.leagueLeaders(in: year, for: stat)
    if path.count >= 5, path[3] == "games", let id = Int(path[4]), let player = leaders.first(where: { $0.id == id }) {
        let rows = game.leaderGames(for: id, season: year, stat: stat)
        var back = Choice("focus", "Back to leaders", option: base)
        back.focusKey = String(id)
        var subtitle = "\(scopeLabel) · \(stat.label) · \(player.total.formatted()) total"
        if let coverage = game.leaderGameCoverage(for: player, season: year, games: rows) { subtitle += " · " + coverage }
        return individualGamesPage(game, id: id, name: player.name, rows: rows, stat: stat, subtitle: subtitle,
            actions: [back], base: base + "/games/\(id)", fixture: path.count == 6 ? Int(path[5]) : nil)
    }
    var page = Page(screen: base, title: stat.label, subtitle: "\(scopeLabel) · Regular season",
                    columns: ["Player", "Rank", stat.label])
    page.actions = [Choice("navigate", "Statistic", option: base + "/stat"), Choice("navigate", "Season", option: base + "/years")]
    if let year, game.history.contains(where: { $0.year == year }) {
        page.actions.append(Choice("navigate", "\(year) season", option: "History/\(year)"))
    }
    if leaders.isEmpty { page.subtitle += " · No qualifying plays yet." }
    page.rows = leaders.map { row in
        let card = row.athlete.map { athlete in
            let file = game.playerAffiliation(row.id)
            let name = file.club.flatMap { game.clubs.indices.contains($0) ? game.clubs[$0].name : nil }
            return PlayerCardFace(athlete, career: game.id, affiliation: name ?? (file.retired ? "League archive" : "Free agent"),
                                  edition: file.retired ? "Retired player file" : "Current player file",
                                  grade: "#\(row.rank)", gradeLabel: "League rank", context: row.total.formatted(), contextLabel: stat.label)
        }
        let facts = row.contributions.map { part in
            let team = part.club.flatMap { game.clubs.indices.contains($0) ? game.clubs[$0].name : nil } ?? "Club unrecorded"
            return "\(part.year) · \(team) · \(part.total.formatted())"
        }
        return Entry(key: String(row.id), cells: [row.name, String(row.rank), row.total.formatted()], detail: facts.joined(separator: "\n"),
                     actions: [Choice("navigate", "Games", option: base + "/games/\(row.id)")], card: card,
                     additionalStats: stat == .receiving ? game.receivingAlignmentRows(for: row.id, season: year) : nil)
    }
    return page
}
