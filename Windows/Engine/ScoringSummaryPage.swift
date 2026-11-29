import Foundation

func scoringSummaryPage(_ career: Career, summary: GameScoringSummary, home: Int, away: Int,
                        homeScore: Int, awayScore: Int, film: [PlayEvent], back: String, room: String) -> Page {
    let visitor = career.clubs[away].name, host = career.clubs[home].name
    var page = Page(screen: room, title: "Scoring plays",
                    subtitle: "\(summary.finalLabel) · \(visitor) \(awayScore) at \(host) \(homeScore)",
                    columns: ["Time", "Scoring club", "Scorer / play", "Away–Home"])
    page.actions = [Choice("navigate", "Back to game film", option: back)]
    page.identity = ClubIdentity.all[home]
    page.visiting = ClubIdentity.all[away]
    let name = career.filmNameLookup()
    let clips = Set(film.map(\.id))
    page.rows = summary.plays.reversed().map { row in
        let club = career.clubs[row.clubID].name
        let detail = ["\(row.clock) · \(club)", row.description(name: name), "\(row.change(home: home)) · \(row.scoreChange(home: home)) away–home", row.conversion].compactMap { $0 }
        var replay = Choice("focus", "Watch this snap", option: back)
        replay.focusKey = String(row.id)
        return Entry(key: String(row.id), cells: [row.clock, club, row.description(name: name), row.score],
                     detail: detail.joined(separator: "\n"), actions: clips.contains(row.id) ? [replay] : [])
    }
    if page.rows.isEmpty { page.subtitle += " · No scoring plays" }
    return page
}
