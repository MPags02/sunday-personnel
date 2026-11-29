import Foundation

func scoringSummaryPage(_ career: Career, summary: GameScoringSummary, home: Int, away: Int,
                        homeScore: Int, awayScore: Int, film: [PlayEvent], back: String, room: String) -> Page {
    let visitor = career.clubs[away].name, host = career.clubs[home].name
    var page = Page(screen: room, title: "Scoring plays",
                    subtitle: "\(summary.finalLabel) · \(visitor) \(awayScore) at \(host) \(homeScore)",
                    columns: ["Time", "Club", "Scorer / play", "Score"])
    page.actions = [Choice("navigate", "Back to game film", option: back)]
    page.identity = ClubIdentity.all[home]
    page.visiting = ClubIdentity.all[away]
    let name = career.filmNameLookup()
    let clips = Set(film.map(\.id))
    if let decisive = summary.decisivePlay(home: home), decisive.id != summary.plays.last?.id {
        var jump = Choice("focus", "Deciding score", option: room)
        jump.focusKey = String(decisive.id)
        page.actions.append(jump)
    }
    page.rows = summary.plays.reversed().map { row in
        let club = career.clubs[row.clubID].name
        let deciding = summary.decidingScore(for: row, home: home)
        let scorer = row.description(name: name)
        let headline = row.headline(decision: deciding, name: name)
        let headlineClub = deciding == .defensiveTry ? row.defensiveTryReturn.map { career.clubs[$0.clubID].name } ?? club : club
        let originalScore = deciding == .defensiveTry ? scorer + " · " + club : scorer
        let detail = [deciding?.rawValue, "\(row.clock) · \(headlineClub)", originalScore,
                      "\(row.change(home: home)) · \(row.scoreChange(home: home)) away–home",
                      row.conversionDetail(name: name, clubName: { career.clubs[$0].name }), row.drive?.label].compactMap { $0 }
        var replay = Choice("focus", "Watch this snap", option: back)
        replay.focusKey = String(row.id)
        return Entry(key: String(row.id), cells: [row.clock, headlineClub, headline, row.score],
                     detail: detail.joined(separator: "\n"), actions: clips.contains(row.id) ? [replay] : [])
    }
    if page.rows.isEmpty { page.subtitle += " · No scoring plays" }
    return page
}
