import Foundation

func filmArchivePage(_ game: Career, room: String) -> Page {
    let archive = game.filmArchive ?? []
    let path = room.split(separator: "/")
    if path.count >= 3, path[2] == "Book", let id = Int(path[1]),
       let entry = game.opposingPlayoffBook(year: id / 1_000, fixture: id % 1_000),
       let book = entry.book.read() {
        return archivedBookPage(game, entry: entry, book: book, room: room)
    }
    if let value = path.dropFirst().first, let id = Int(value),
       let entry = archive.last(where: { $0.id == id }) {
        if path.count == 3, path[2] == "Scoring", let summary = entry.recordedScoringSummary {
            return scoringSummaryPage(game, summary: summary, home: entry.home, away: entry.away,
                                      homeScore: entry.homePoints, awayScore: entry.awayPoints, film: entry.plays,
                                      back: "Archive/\(id)", room: room)
        }
        if path.count >= 3, path[2] == "Book", let book = entry.gameBook?.read() {
            return archivedBookPage(game, entry: entry, book: book, room: room)
        }
        var page = Page(screen: room, title: "\(game.clubs[entry.away].name) at \(game.clubs[entry.home].name)",
                        subtitle: "\(entry.year) · \(game.weekName(for: entry.week)) · Final \(entry.awayPoints)–\(entry.homePoints)",
                        columns: ["Time", "Club", "Play", "Yards"])
        page.actions = [Choice("navigate", "Back to film archive", option: "Archive")]
        if entry.gameBook != nil { page.actions.append(Choice("navigate", "Box score", option: "Archive/\(id)/Book")) }
        if entry.recordedScoringSummary != nil { page.actions.insert(Choice("navigate", "Scoring plays", option: "Archive/\(id)/Scoring"), at: 0) }
        page.identity = ClubIdentity.all[entry.home]
        page.visiting = ClubIdentity.all[entry.away]
        let name = game.filmNameLookup()
        page.rows = entry.keyPlays.map { play in
            let note = entry.reviewPlayID == play.id ? entry.reviewNote : nil
            return gameFilmRow(play, in: game, name: name, staffReview: note, finalChance: entry.finalChancePlayID == play.id)
        }
        return page
    }
    var page = Page(screen: "Archive", title: "Film archive", subtitle: "Your club's games and league championships.", columns: ["Season / week", "Matchup", "Final"])
    page.actions = [Choice("navigate", "Latest game", option: "Film")]
    page.rows = game.clubFilmArchive.reversed().map { entry in
        let matchup = game.clubs[entry.away].name + " at " + game.clubs[entry.home].name
        return Entry(key: String(entry.id), cells: ["\(entry.year) · \(game.weekName(for: entry.week))", matchup, "\(entry.awayPoints)–\(entry.homePoints)"],
                     detail: entry.reviewNote ?? "\(entry.plays.count) archived plays.",
                     actions: [Choice("navigate", "Open game film", option: "Archive/\(entry.id)")])
    }
    return page
}

private func archivedBookPage(_ game: Career, entry: any GameBookFixture, book: GameBook, room: String) -> Page {
    let base = "Archive/\(entry.year * 1_000 + entry.fixture)"
    let away = game.clubs[entry.away].name, home = game.clubs[entry.home].name
    let score = "\(entry.year) · \(game.weekName(for: entry.week)) · \(away) \(entry.awayPoints) at \(home) \(entry.homePoints)"
    let path = room.split(separator: "/")
    let side = path.count > 3 ? path[3] : nil
    if side == "Away" || side == "Home" {
        let visiting = side == "Away"
        let team = visiting ? away : home
        let players = visiting ? book.away : book.home
        if path.count == 6, path[4] == "allowed", let id = Int(path[5]),
           let player = players.first(where: { $0.id == id }), let tape = book.sackPlays {
            var page = Page(screen: room, title: player.name + " · Sacks allowed", subtitle: score,
                            columns: ["Time", "Quarterback", "Result", "Pressure"])
            page.actions = [Choice("navigate", "Back to player lines", option: base + (visiting ? "/Book/Away" : "/Book/Home"))]
            let name = game.filmNameLookup()
            page.rows = tape.filter { $0.sackAllowedBy == id }.map { gameFilmRow($0, in: game, name: name, focus: .sacks) }
            return page
        }
        var page = Page(screen: room, title: team + " player lines", subtitle: score,
                        columns: ["Player", "Pos", "Game line"])
        page.actions = [Choice("navigate", "Team totals", option: base + "/Book"),
                        Choice("navigate", "Other club", option: base + (visiting ? "/Book/Home" : "/Book/Away"))]
        page.rows = players.map { p in
            let card = PlayerCardFace(archived: p, career: game.id, club: team, entry: entry, away: visiting)
            let headline = p.line.headline(at: p.position)
            let hasSack = book.sackPlays?.contains { $0.sackAllowedBy == p.id } == true
            let actions = hasSack ? [Choice("navigate", "Watch sacks allowed", option: room + "/allowed/\(p.id)")] : []
            return Entry(key: String(p.id), cells: [p.name, p.position?.rawValue ?? "—", headline],
                         detail: headline, actions: actions, card: card, additionalStats: p.line.supportingFacts(at: p.position))
        }
        return page
    }
    var page = Page(screen: room, title: "Box score", subtitle: score, columns: ["Team total", "Away", "Home"])
    page.actions = [Choice("navigate", away + " players", option: base + "/Book/Away"),
                    Choice("navigate", home + " players", option: base + "/Book/Home")]
    if let film = entry as? FilmEntry {
        page.actions.append(Choice("navigate", "Key plays", option: base))
        if film.recordedScoringSummary != nil {
            page.actions.insert(Choice("navigate", "Scoring plays", option: base + "/Scoring"), at: 0)
        }
    } else if entry.year == game.year {
        page.actions.append(Choice("navigate", "Back to round", option: "Schedule/\(entry.week)"))
    } else {
        page.actions.append(Choice("navigate", "Back to playoff results", option: "History/\(entry.year)/Playoffs"))
    }
    page.rows = book.totals.map { total in
        Entry(key: total.label, cells: [total.label, String(total.away), String(total.home)],
              detail: "\(away) · \(total.away)\n\(home) · \(total.home)")
    }
    return page
}
