import Foundation

func leagueHistoryPage(_ career: Career, room: String) -> Page {
    let path = room.split(separator: "/")
    if path.count > 1, path[1] == "Retired" { return retiredPlayersPage(career, room: room, path: path) }
    if path.count > 1, path[1] == "Coaches" { return coachingHistoryPage(career, room: room) }
    if let page = honorsHistoryPage(career, room: room, path: path) { return page }
    let coachMoves = career.staffOffice?.appointments ?? []
    let finals = (career.filmArchive ?? []).filter { $0.week == career.championshipWeek }
    guard path.count >= 2, let year = Int(path[1]), let finish = career.history.first(where: { $0.year == year }) else {
        var page = Page(screen: "History", title: "League history",
                        subtitle: career.history.isEmpty ? "The first championship is still ahead." : "Choose a season to revisit the final, awards and standings.",
                        columns: ["Season", "Champion", "Runner-up"])
        page.actions = [Choice("navigate", "Back to standings", option: "Standings")]
        if career.retirees?.isEmpty == false { page.actions.insert(Choice("navigate", "Retired players", option: "History/Retired"), at: 0) }
        if !coachMoves.isEmpty { page.actions.insert(Choice("navigate", "Coaching history", option: "History/Coaches"), at: 0) }
        page.actions.insert(contentsOf: honorsHistoryActions(career), at: 0)
        page.rows = career.history.reversed().map { season in
            let champion = career.clubs[season.champion].name, runner = career.clubs[season.runnerUp].name
            let final = finals.last { $0.year == season.year }
            let score = final.map { "\n\n\(career.clubs[$0.away].name) \($0.awayPoints) at \(career.clubs[$0.home].name) \($0.homePoints)" } ?? ""
            return Entry(key: String(season.year), cells: [String(season.year), champion, runner],
                         detail: "\(season.year) champions · \(champion)\(score)",
                         actions: [Choice("navigate", "Open season", option: "History/\(season.year)")], clubID: season.champion)
        }
        return page
    }
    let base = "History/\(year)"
    let final = finals.last { $0.year == year }
    let playoffs = career.recordedPlayoffGames(in: year)
    if path.last == "Playoffs" {
        var page = Page(screen: room, title: "\(year) playoff results",
                        subtitle: playoffs.count == 13 ? "13 final results" : "\(playoffs.count) of 13 playoff results on file",
                        columns: ["Round", "Matchup", "Final"])
        page.actions = [Choice("navigate", "Back to season", option: base)]
        page.rows = playoffs.map { game in
            let result = game.result
            let matchup = "\(career.clubs[result.away].name) at \(career.clubs[result.home].name)"
            let score = "\(result.awayPoints)–\(result.homePoints)"
            let archive = "Archive/\(game.id)"
            var actions = [Choice("navigate", "Box score", option: archive + "/Book")]
            if case .film(let film) = game {
                if film.gameBook == nil { actions = [] }
                actions.append(Choice("navigate", "Open game film", option: archive))
            }
            return Entry(key: String(game.id), cells: [career.weekName(for: result.week), matchup, score],
                         detail: "\(matchup) · Final \(score)", actions: actions)
        }
        return page
    }
    if path.last == "Final", let final {
        var film = filmArchivePage(career, room: "Archive/\(final.id)")
        film.screen = room
        film.actions = [Choice("navigate", "Back to \(year) season", option: base)]
            + film.actions.filter { $0.option?.hasSuffix("/Book") == true }
        return film
    }
    let champion = career.clubs[finish.champion], runner = career.clubs[finish.runnerUp]
    var page = Page(screen: base, title: "\(year) season", subtitle: "\(champion.name) won the championship.",
                    columns: ["Award / club", "Recipient / record", "Season result"])
    page.identity = ClubIdentity.all[champion.id]
    page.actions = [Choice("navigate", "League leaders", option: "Leaders/\(year)/passing"), Choice("navigate", "All seasons", option: "History")]
    if coachMoves.contains(where: { $0.year == year }) {
        page.actions.insert(Choice("navigate", "Coaching history", option: "History/Coaches/\(year)"), at: 0)
    }
    if !playoffs.isEmpty { page.actions.insert(Choice("navigate", "Playoff results", option: base + "/Playoffs"), at: 0) }
    if career.honorRoll(year: year) != nil {
        page.actions.insert(Choice("navigate", "All-Pro and Pro Bowl", option: "History/Honors/\(year)"), at: 0)
    }
    if career.hallOfFame?.contains(where: { $0.year == year }) == true {
        page.actions.insert(Choice("navigate", "Hall of Fame vote", option: "History/Hall of Fame/\(year)"), at: 0)
    }
    let score = final.map { "\(career.clubs[$0.away].name) \($0.awayPoints) at \(career.clubs[$0.home].name) \($0.homePoints)" }
    page.rows = [Entry(key: "final", cells: ["Championship", champion.name, "vs \(runner.name)"],
                       detail: score ?? "\(champion.name) beat \(runner.name).",
                       actions: final == nil ? [] : [Choice("navigate", "Championship film", option: base + "/Final")], clubID: champion.id)]
    if let honors = career.honors?.first(where: { $0.year == year }) {
        let people = career.currentPersonnel()
        for (award, id, name) in honors.recipients where id >= 0 {
            let seasons = career.priorSeasons(id)
            let season = seasons.first { $0.year == year }
            let retired = career.retirees?.last { $0.id == id }
            let seasonClub = season.flatMap { career.clubs.indices.contains($0.club) ? career.clubs[$0.club].name : nil }
            var detail = ["\(year) \(award) · \(name)"]
            if let season {
                detail += career.seasonStatLines(season, at: people[id]?.player.position ?? retired?.athlete.position)
            }
            let card = (people[id]?.player ?? retired?.athlete).map { player -> PlayerCardFace in
                let team = people[id]?.club ?? retired?.clubID ?? -1
                let affiliation = career.clubs.indices.contains(team) ? career.clubs[team].name : (retired == nil ? "Free agent" : "League archive")
                let filed = seasons.reversed().compactMap(\.grade).first
                return PlayerCardFace(player, career: career.id, affiliation: affiliation,
                                      edition: retired.map { "Retired \($0.year) · career file" } ?? "Current player file",
                                      grade: filed.map(String.init) ?? "—", gradeLabel: "Last filed grade",
                                      context: String(year), contextLabel: "Award season")
            }
            var notes = career.awardHistory(for: id) + seasons.reversed().map { row in
                career.seasonStatLines(row, at: people[id]?.player.position ?? retired?.athlete.position).joined(separator: "\n")
            }
            if let pick = career.collegeFile(for: id) {
                if let slot = pick.draftSlot, let team = pick.teamID, career.clubs.indices.contains(team) {
                    notes.append("Drafted #\(slot) by \(career.clubs[team].name) out of \(pick.school).")
                } else {
                    notes.append(career.collegeEntry(for: pick))
                }
                notes.append(contentsOf: pick.originalScoutingNotes)
                if let usage = career.rookieWorkload(for: pick) { notes.append(usage) }
            }
            page.rows.append(Entry(key: award, cells: [award, name, seasonClub ?? ""], detail: detail.joined(separator: "\n\n"),
                                   card: card, careerNotes: notes))
        }
    }
    for standing in Standings.ranked(finish.standings) {
        let club = career.clubs[standing.id]
        page.rows.append(Entry(key: "club-\(club.id)", cells: [club.name, standing.label, "\(standing.pointsFor) PF · \(standing.pointsAgainst) PA"],
                               detail: "\(year) regular season · \(club.name)\n\n\(standing.label) · \(standing.pointsFor) points for · \(standing.pointsAgainst) points against",
                               actions: [Choice("navigate", "Current club report", option: "Club/\(club.id)")], clubID: club.id))
    }
    return page
}

private func retiredPlayersPage(_ career: Career, room: String, path: [Substring]) -> Page {
    let base = "History/Retired"
    if path.count == 3, let id = Int(path[2]), let record = career.retirees?.first(where: { $0.id == id }) {
        let player = record.athlete, team = career.retirementClub(record)
        let seasons = career.priorSeasons(id)
        let filed = seasons.reversed().compactMap(\.grade).first
        var page = Page(screen: room, title: player.name, subtitle: "Retired after \(record.year) · \(team)",
                        columns: ["Player", "Pos", "Last club", "Retired"])
        page.actions = [Choice("navigate", "Back to retired players", option: base)]
        let face = PlayerCardFace(player, career: career.id, affiliation: team, edition: "Retired after \(record.year)",
                                  grade: filed.map(String.init) ?? "—", gradeLabel: "Last filed grade",
                                  context: String(seasons.count), contextLabel: "Recorded seasons")
        page.rows = [Entry(key: String(id), cells: [player.name, player.position.rawValue, team, String(record.year)],
                           detail: page.subtitle, card: face,
                           careerNotes: careerFileNotes(career, player: player, observer: career.userClub, moves: career.playerMoves(id)),
                           reports: PlayerReports(career, player: player, observer: career.userClub))]
        return page
    }
    var page = Page(screen: base, title: "Retired players", subtitle: "Search by player, position, last club or retirement year.",
                    columns: ["Player", "Pos", "Last club", "Retired"])
    page.actions = [Choice("navigate", "League history", option: "History")]
    page.rows = career.retirementDirectory.map { record in
        let player = record.athlete, team = career.retirementClub(record)
        return Entry(key: String(player.id), cells: [player.name, player.position.rawValue, team, String(record.year)],
                     detail: "Retired after \(record.year) · \(team)",
                     actions: [Choice("navigate", "Open player file", option: "\(base)/\(player.id)")])
    }
    return page
}
