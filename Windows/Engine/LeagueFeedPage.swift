func leagueFeedPage(_ career: Career) -> Page {
    let headlines = career.leagueFeed
    let room = "League feed"
    var page = Page(screen: room, title: room, subtitle: headlines.isEmpty ? "No league headlines yet." : "",
                    columns: ["When", "Event", "Headline"])
    page.actions = [Choice("navigate", "Back to Office", option: "Office")]
    let people = career.currentPersonnel()
    page.rows = headlines.map { headline in
        let cells = [headline.period(regularSeasonWeeks: career.regularSeasonWeeks), headline.kind.rawValue, headline.summary]
        var row = Entry(key: headline.id, cells: cells, detail: headline.summary)
        if let player = headline.playerID {
            row = playerFileEntry(career, player: player, key: headline.id, cells: cells, detail: headline.summary)
            if let club = people[player]?.club, career.clubs.indices.contains(club),
               career.clubs[club].players.contains(where: { $0.id == player }) {
                let room = career.userClub == club ? "Roster" : "Club/\(club)"
                var action = Choice("focus", "Open player file", option: room)
                action.focusKey = String(player)
                row.actions = [action]
            }
        }
        if row.actions.isEmpty, let club = headline.clubID, career.clubs.indices.contains(club) {
            row.actions = [Choice("navigate", "Open club report", option: "Club/\(club)")]
        } else if headline.kind == .honors {
            row.actions = [Choice("navigate", "Open season honors", option: "History/Honors/\(headline.year)")]
        }
        return row
    }
    return page
}
