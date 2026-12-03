import Foundation

func matchupPage(_ game: Career, club: GameClub, fixture: Fixture) -> Page {
    let opponent = game.clubs[fixture.home == club.id ? fixture.away : fixture.home]
    let own = game.weeklyPlan(for: club.id, against: opponent.id)
    let other = game.weeklyPlan(for: opponent.id, against: club.id)
    let summary = "\(game.weekName) · \(game.clubs[fixture.away].name) at \(game.clubs[fixture.home].name)"
    var page = Page(screen: "Matchup", title: "Matchup brief", subtitle: summary,
                    columns: ["Assignment", "Player / scheme"])
    page.actions = [Choice("navigate", "Back to office", option: "Office"),
                    Choice("navigate", "Opponent report", option: "Club/\(opponent.id)")]

    func player(_ athlete: Athlete, role: String, file: String, facts: [String]) -> Entry {
        Entry(key: String(athlete.id), cells: [role, game.nameWithOverall(athlete, observer: club.id)], detail: facts.joined(separator: "\n"),
              actions: [Choice("focus", "Open \(athlete.name)’s file", option: file)])
    }
    let rivalFile = "Club/\(opponent.id)"
    if let duel = own.protectionMatchup {
        let matchup = "\(duel.lane.rawValue) · \(game.nameWithUnbrokenOverall(duel.blocker, observer: club.id)) vs. \(game.nameWithUnbrokenOverall(duel.rusher, observer: club.id))"
        var blocking = [matchup]
        if let line = game.statistics[duel.blocker.id], let headline = line.protectionHeadline {
            blocking.append(headline)
            if let film = line.film { blocking.append("Pressures allowed · \(film.pressuresAllowed)") }
        }
        blocking.append(own.protectionNote)
        page.rows.append(player(duel.blocker, role: "Blocker", file: "Roster", facts: blocking))
        var rush = [matchup]
        if let line = game.statistics[duel.rusher.id], let reps = line.film?.rushOpportunities, reps > 0 {
            rush.append("\(line.defensiveSacks.formatted()) sacks · \(line.pressures) pressures on \(reps) rushes")
        }
        page.rows.append(player(duel.rusher, role: "Rusher", file: rivalFile, facts: rush))
    }
    if let receiver = club.depth(at: .wr).first(where: { $0.weeksOut == 0 }),
       let corner = opponent.depth(at: .cb).first(where: { $0.weeksOut == 0 }) {
        let matchup = "Outside matchup · \(game.nameWithUnbrokenOverall(receiver, observer: club.id)) vs. \(game.nameWithUnbrokenOverall(corner, observer: club.id))"
        var receiving = [matchup]
        if let line = game.statistics[receiver.id], line.targets > 0 {
            receiving.append("Season film · \(line.catches) catches on \(line.targets) targets · \(line.receivingYards) yards")
        }
        page.rows.append(player(receiver, role: "Receiver", file: "Roster", facts: receiving))
        var coverage = [matchup]
        if let firstReads = game.statistics[corner.id]?.film?.firstReadWindowSummary {
            coverage.append("Season film · " + firstReads)
        }
        page.rows.append(player(corner, role: "Corner", file: rivalFile, facts: coverage))
    }
    let offense = own.team.plan, defense = other.team.plan
    if let note = own.readOptionNote {
        page.rows.append(Entry(key: "read-option", cells: ["Run package", "Read option"], detail: note))
    }
    let extra = offense.baseProtectionShare
    let blitz = defense.baseBlitzRate
    page.rows.append(Entry(key: "offense", cells: ["Our offense", offense.offense.rawValue],
                           detail: "Planned extra protection · \(Int((extra * 100).rounded()))%\n\(own.protectionNote)"))
    page.rows.append(Entry(key: "opponent-defense", cells: ["Their defense", defense.defense.rawValue],
                           detail: "Base blitz calls · \(Int((blitz * 100).rounded()))%\n\(other.coverageNote)"))
    page.rows.append(Entry(key: "defense", cells: ["Our defense", own.team.plan.defense.rawValue],
                           detail: own.coverageNote))
    return page
}
