import Foundation

func calendarPage(_ game: Career) -> Page {
    let prefs = game.advancePreferences ?? AdvancePreferences()
    var p = Page(screen: "Calendar", title: "Advance calendar", subtitle: "Each completed week saves. The calendar pauses at the trade deadline, playoff field and your selected decisions.", columns: ["Pause for", "Setting"])
    if game.week + 4 < game.seasonReviewWeek { p.actions.append(Choice("advanceCalendar", "Four weeks", option: String(game.week + 4))) }
    if game.week < game.firstPlayoffWeek { p.actions.append(Choice("advanceCalendar", "To the playoffs", option: String(game.firstPlayoffWeek))) }
    p.actions.append(Choice("advanceCalendar", "To season review", option: String(game.seasonReviewWeek)))
    let options = [("injury", "Starting player injured", prefs.starterInjury, "Review the depth chart when a healthy starter goes down, including a backup who was starting for an injured teammate."),
                   ("trade", "New trade offer", prefs.tradeCalls, "Pause when a rival submits a new offer to your club."),
                   ("scouting", "Scouting time", prefs.scoutingUpdates, "Pause when a pinned prospect has a workout, interview or board-role film study available.")]
    p.rows = options.map { key, title, on, detail in
        Entry(key: key, cells: [title, on ? "On" : "Off"], detail: detail,
              actions: [Choice("calendarPreference", on ? "Turn off" : "Turn on")])
    }
    return p
}

func schedulePage(_ game: Career, room: String, user: Int) -> Page {
    let current = min(game.week, game.championshipWeek)
    let week = max(1, min(game.championshipWeek, Int(room.split(separator: "/").dropFirst().first ?? "") ?? current))
    var page = Page(screen: "Schedule/\(week)", title: game.weekName(for: week), subtitle: "\(game.year) league schedule", columns: ["Away", "Home", "Score"])
    if week > 1 { page.actions.append(Choice("navigate", "Previous week", option: "Schedule/\(week - 1)")) }
    if week < game.championshipWeek { page.actions.append(Choice("navigate", "Next week", option: "Schedule/\(week + 1)")) }
    if week != current { page.actions.append(Choice("navigate", "Current week", option: "Schedule")) }
    let fixtures = game.schedule.filter { $0.week == week }.sorted { $0.includes(user) && !$1.includes(user) }
    let fields = week >= game.firstPlayoffWeek ? (0..<2).map { game.playoffPicture(conference: $0) } : []
    func teamName(_ id: Int) -> String {
        fields.isEmpty ? game.clubs[id].name : fields[id / 16].seededName(id) { game.clubs[$0].name }
    }
    for fixture in fixtures {
        let away = game.clubs[fixture.away], home = game.clubs[fixture.home]
        let score: String
        if let a = fixture.awayScore, let h = fixture.homeScore { score = "\(a)–\(h) · Final" }
        else { score = "Upcoming" }
        var actions = [Choice("navigate", away.name, option: "Club/\(away.id)"), Choice("navigate", home.name, option: "Club/\(home.id)")]
        if let film = game.archivedGame(for: fixture) {
            actions.insert(Choice("navigate", "Open game film", option: "Archive/\(film.id)"), at: 0)
        } else if fixture.week >= game.firstPlayoffWeek, fixture.played,
                  game.opposingPlayoffBook(year: game.year, fixture: fixture.id) != nil {
            actions.insert(Choice("navigate", "Box score", option: "Archive/\(game.year * 1_000 + fixture.id)/Book"), at: 0)
        }
        page.rows.append(Entry(key: String(fixture.id), cells: [teamName(away.id), teamName(home.id), score], detail: "\(teamName(away.id)) at \(teamName(home.id))\n\n\(score)", actions: actions))
    }
    if fixtures.isEmpty { page.subtitle += " · Matchups will be set after the previous round." }
    else if !fixtures.contains(where: { $0.includes(user) }) {
        page.subtitle += week < game.firstPlayoffWeek ? " · Your club has a bye." : " · " + fields[user / 16].status(for: user, entering: week) { game.clubs[$0].name }
    }
    return page
}
