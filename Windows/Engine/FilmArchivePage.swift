import Foundation

func filmArchivePage(_ game: Career, room: String) -> Page {
    let archive = game.filmArchive ?? []
    let path = room.split(separator: "/")
    if let value = path.dropFirst().first, let id = Int(value),
       let entry = archive.last(where: { $0.id == id }) {
        if path.count >= 3, path[2] == "Book", let book = entry.gameBook?.read() {
            return archivedBookPage(game, entry: entry, book: book, room: room)
        }
        var page = Page(screen: room, title: "\(game.clubs[entry.away].name) at \(game.clubs[entry.home].name)",
                        subtitle: "\(entry.year) · \(Career.weekName(entry.week)) · Final \(entry.awayPoints)–\(entry.homePoints)",
                        columns: ["Time", "Possession", "Play", "Yards"])
        page.actions = [Choice("navigate", "Back to film archive", option: "Archive")]
        if entry.gameBook != nil { page.actions.append(Choice("navigate", "Box score", option: "Archive/\(id)/Book")) }
        page.identity = ClubIdentity.all[entry.home]
        page.visiting = ClubIdentity.all[entry.away]
        let name = game.filmNameLookup()
        page.rows = entry.plays.map { play in
            let note = entry.reviewPlayID == play.id ? entry.reviewNote : nil
            return gameFilmRow(play, in: game, name: name, staffReview: note)
        }
        return page
    }
    var page = Page(screen: "Archive", title: "Film archive", subtitle: "Your club's games and league championships.", columns: ["Season / week", "Matchup", "Final"])
    page.actions = [Choice("navigate", "Latest game", option: "Film")]
    page.rows = archive.reversed().map { entry in
        let matchup = game.clubs[entry.away].name + " at " + game.clubs[entry.home].name
        return Entry(key: String(entry.id), cells: ["\(entry.year) · \(Career.weekName(entry.week))", matchup, "\(entry.awayPoints)–\(entry.homePoints)"],
                     detail: entry.reviewNote ?? "\(entry.plays.count) archived plays.",
                     actions: [Choice("navigate", "Open game film", option: "Archive/\(entry.id)")])
    }
    return page
}

private func archivedBookPage(_ game: Career, entry: FilmEntry, book: GameBook, room: String) -> Page {
    let base = "Archive/\(entry.id)"
    let away = game.clubs[entry.away].name, home = game.clubs[entry.home].name
    let score = "\(entry.year) · \(Career.weekName(entry.week)) · \(away) \(entry.awayPoints) at \(home) \(entry.homePoints)"
    let side = room.split(separator: "/").last
    if side == "Away" || side == "Home" {
        let visiting = side == "Away"
        let team = visiting ? away : home
        let players = visiting ? book.away : book.home
        var page = Page(screen: room, title: team + " player lines", subtitle: score,
                        columns: ["Player", "Pos", "Snaps"])
        page.actions = [Choice("navigate", "Team totals", option: base + "/Book"),
                        Choice("navigate", "Other club", option: base + (visiting ? "/Book/Home" : "/Book/Away"))]
        page.rows = players.map { p in
            let card = PlayerCardFace(archived: p, career: game.id, club: team, entry: entry, away: visiting)
            return Entry(key: String(p.id), cells: [p.name, p.position?.rawValue ?? "—", String(p.line.snaps)],
                         detail: p.line.boxFacts.joined(separator: "\n"), card: card)
        }
        return page
    }
    var page = Page(screen: room, title: "Box score", subtitle: score, columns: ["Team total", "Away", "Home"])
    page.actions = [Choice("navigate", away + " players", option: base + "/Book/Away"),
                    Choice("navigate", home + " players", option: base + "/Book/Home"),
                    Choice("navigate", "Key plays", option: base)]
    page.rows = book.totals.map { total in
        Entry(key: total.label, cells: [total.label, String(total.away), String(total.home)],
              detail: "\(away) · \(total.away)\n\(home) · \(total.home)")
    }
    return page
}
