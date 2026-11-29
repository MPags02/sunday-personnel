import Foundation

func leagueHistoryPage(_ career: Career, room: String) -> Page {
    let path = room.split(separator: "/")
    let finals = (career.filmArchive ?? []).filter { $0.week == 22 }
    guard path.count >= 2, let year = Int(path[1]), let finish = career.history.first(where: { $0.year == year }) else {
        var page = Page(screen: "History", title: "League history",
                        subtitle: career.history.isEmpty ? "The first championship is still ahead." : "Choose a season to revisit the final, awards and standings.",
                        columns: ["Season", "Champion", "Runner-up"])
        page.actions = [Choice("navigate", "Back to standings", option: "Standings")]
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
    let score = final.map { "\(career.clubs[$0.away].name) \($0.awayPoints) at \(career.clubs[$0.home].name) \($0.homePoints)" }
    page.rows = [Entry(key: "final", cells: ["Championship", champion.name, "vs \(runner.name)"],
                       detail: score ?? "\(champion.name) beat \(runner.name).",
                       actions: final == nil ? [] : [Choice("navigate", "Championship film", option: base + "/Final")], clubID: champion.id)]
    if let honors = career.honors?.first(where: { $0.year == year }) {
        let awards = [("Most valuable player", honors.mvp, honors.mvpName), ("Defender of the year", honors.defender, honors.defenderName),
                      ("Rookie of the year", honors.rookie, honors.rookieName)]
        let people = career.currentPersonnel()
        for (award, id, name) in awards where id >= 0 {
            let seasons = career.priorSeasons(id)
            let season = seasons.first { $0.year == year }
            let retired = career.retirees?.last { $0.id == id }
            let seasonClub = season.flatMap { career.clubs.indices.contains($0.club) ? career.clubs[$0.club].name : nil }
            let splits = season?.splits?.keys.sorted().compactMap { team -> String? in
                guard career.clubs.indices.contains(team), let line = season?.splits?[team] else { return nil }
                return "\(career.clubs[team].name) · \(line.snaps) snaps"
            } ?? []
            var detail = ["\(year) \(award) · \(name)"]
            if let season {
                let snaps = "\(season.line.snaps) snaps"
                let stats = season.line.boxSummary
                detail.append([seasonClub, snaps, stats == snaps ? nil : stats].compactMap { $0 }.joined(separator: " · "))
            }
            detail += splits
            let card = (people[id]?.player ?? retired?.athlete).map { player -> PlayerCardFace in
                let team = people[id]?.club ?? retired?.clubID ?? -1
                let affiliation = career.clubs.indices.contains(team) ? career.clubs[team].name : (retired == nil ? "Free agent" : "League archive")
                let filed = seasons.reversed().compactMap(\.grade).first
                return PlayerCardFace(player, career: career.id, affiliation: affiliation,
                                      edition: retired.map { "Retired \($0.year) · career file" } ?? "Current player file",
                                      grade: filed.map(String.init) ?? "—", gradeLabel: "Last filed grade",
                                      context: String(year), contextLabel: "Award season")
            }
            var notes = seasons.reversed().map { row in
                let team = career.clubs.indices.contains(row.club) ? career.clubs[row.club].name : "Club unrecorded"
                return "\(row.year) · \(team)\n\(row.line.boxSummary)"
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
