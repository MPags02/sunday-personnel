import Foundation

func gameFilmRow(_ play: PlayEvent, in career: Career) -> Entry {
    let clock = String(format: "Q%d  %d:%02d", play.quarter, play.seconds / 60, play.seconds % 60)
    var notes = [play.detail]
    if let attack = play.attack, let cover = play.coverage {
        notes.append("\(attack.rawValue) vs \(cover.rawValue) · \(play.extraBlocker == true ? "Back in protection" : "Back available")")
    }
    if let pass = play.pass {
        notes.append(String(format: "Route ready %.2f s · pressure arrival %.2f s · QB decision %.2f s",
                            pass.routeTime, pass.pressureTime, pass.actionTime))
    }
    if play.kind != .kickoff { notes.append("Down \(play.down) and \(play.toGo) · \(play.yards) yd") }
    return Entry(key: String(play.id), cells: [clock, career.clubs[play.offenseID].name, play.kind.rawValue, String(play.yards)],
                 detail: notes.joined(separator: "\n\n"))
}

func boxScorePage(_ career: Career, game: GameRecord, room: String) -> Page {
    let path = room.split(separator: "/")
    let club = path.count >= 2 && Int(path[1]) == game.homeID ? game.homeID : game.awayID
    let other = club == game.homeID ? game.awayID : game.homeID
    let team = career.clubs[club]
    let base = "Box/\(club)"
    let people = career.currentPersonnel()
    let score = "\(career.clubs[game.awayID].name) \(game.awayPoints)   at   \(career.clubs[game.homeID].name) \(game.homePoints)"
    var page = Page(screen: room, title: "Box score · \(team.name)", subtitle: score,
                    columns: ["Team total / player", "Result", "Position"])
    page.identity = ClubIdentity.all[game.homeID]
    page.visiting = ClubIdentity.all[game.awayID]
    if path.count == 4 {
        let plays: [PlayEvent]
        if path[2] == "stat", let stat = BoxStat(rawValue: String(path[3])) {
            page.title = "\(team.name) · \(stat.rawValue)"
            plays = game.events.filter { stat.contribution($0, for: club) != nil }
        } else if path[2] == "player", let player = Int(path[3]), game.participants(for: club).contains(player) {
            page.title = people[player]?.player.name ?? career.priorSeasons(player).last?.name ?? "Player \(player)"
            plays = game.events.filter { $0.includes(player: player) }
        } else { plays = [] }
        page.columns = ["Quarter", "Possession", "Result", "Yards"]
        page.rows = plays.map { gameFilmRow($0, in: career) }
        page.actions = [Choice("navigate", "Back to box score", option: base)]
        return page
    }
    page.actions = [Choice("navigate", "View \(career.clubs[other].name)", option: "Box/\(other)"),
                    Choice("navigate", "All plays", option: "Film")]
    for stat in BoxStat.allCases {
        let values = game.events.compactMap { stat.contribution($0, for: club) }
        let count = values.count
        let total = values.reduce(0, +)
        let row = Entry(key: "stat-\(stat.rawValue)", cells: [stat.rawValue, String(total), ""],
                        detail: "\(stat.rawValue) · \(total)\n\n\(team.name) · \(count) contributing \(count == 1 ? "play" : "plays")",
                        actions: count == 0 ? [] : [Choice("navigate", "Watch contributing plays", option: "\(base)/stat/\(stat.rawValue)")])
        page.rows.append(row)
    }
    for id in game.participants(for: club) {
        guard let line = game.players[id] else { continue }
        let person = people[id]?.player
        let archive = person == nil ? career.priorSeasons(id).last : nil
        let name = person?.name ?? archive?.name ?? "Player \(id)"
        let card = person.map {
            PlayerCardFace($0, career: career.id, affiliation: team.name, edition: "Game film",
                           grade: String(line.snaps), gradeLabel: "Game snaps", context: $0.position.rawValue,
                           contextLabel: "Position", away: club == game.awayID)
        }
        page.rows.append(Entry(key: String(id), cells: [name, "\(line.snaps) snaps", person?.position.rawValue ?? archive?.position?.rawValue ?? ""],
                               detail: line.boxSummary, actions: [Choice("navigate", "Watch player snaps", option: "\(base)/player/\(id)")], card: card))
    }
    return page
}
