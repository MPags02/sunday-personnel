import Foundation

func filmArchivePage(_ game: Career, room: String) -> Page {
    let archive = game.filmArchive ?? []
    if let value = room.split(separator: "/").dropFirst().first, let id = Int(value),
       let entry = archive.last(where: { $0.id == id }) {
        var page = Page(screen: room, title: "\(game.clubs[entry.away].name) at \(game.clubs[entry.home].name)",
                        subtitle: "\(entry.year) · \(Career.weekName(entry.week)) · Final \(entry.awayPoints)–\(entry.homePoints)",
                        columns: ["Time", "Possession", "Play", "Yards"])
        page.actions = [Choice("navigate", "Back to film archive", option: "Archive")]
        page.identity = ClubIdentity.all[entry.home]
        page.visiting = ClubIdentity.all[entry.away]
        page.rows = entry.plays.map { play in
            let stamp = String(format: "Q%d  %d:%02d", play.quarter, play.seconds / 60, play.seconds % 60)
            let note = entry.reviewPlayID == play.id ? entry.reviewNote : nil
            var detail = play.kind == .kickoff ? [play.detail] : ["Down \(play.down) and \(play.toGo)", play.detail]
            if let attack = play.attack, let shell = play.coverage { detail.insert("\(attack.rawValue) against \(shell.rawValue)", at: 1) }
            if let note { detail.insert(note, at: 0) }
            return Entry(key: String(play.id), cells: [stamp, game.clubs[play.filmClubID].name, note == nil ? play.filmResult : "Staff film · " + play.filmResult, play.filmYards],
                         detail: detail.joined(separator: "\n\n"))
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
