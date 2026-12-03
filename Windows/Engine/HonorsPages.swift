import Foundation

/// League honors, the Hall of Fame, record books and club histories. Every route sits under History/ so the
/// pages open in a live career and in a retired GM's archive alike.
func honorsHistoryPage(_ career: Career, room: String, path: [Substring]) -> Page? {
    switch path.count > 1 ? String(path[1]) : "" {
    case "Honors": return honorRollPage(career, path: path)
    case "Hall of Fame": return hallOfFamePage(career, path: path)
    case "Records": return recordBookPage(career, path: path)
    case "Clubs": return clubHistoryPage(career, path: path)
    default: return nil
    }
}

func honorsHistoryActions(_ career: Career) -> [Choice] {
    var actions: [Choice] = []
    if !career.honorSeasons.isEmpty { actions.append(Choice("navigate", "All-Pro and Pro Bowl", option: "History/Honors")) }
    if career.hallOfFame?.isEmpty == false { actions.append(Choice("navigate", "Hall of Fame", option: "History/Hall of Fame")) }
    if !career.history.isEmpty {
        actions.append(Choice("navigate", "Record book", option: "History/Records"))
        actions.append(Choice("navigate", "Club histories", option: "History/Clubs"))
    }
    return actions
}

private func playerFileEntry(_ career: Career, player id: Int, key: String, cells: [String], detail: String) -> Entry {
    let people = career.currentPersonnel()
    let retired = career.retirees?.last { $0.id == id }
    var notes = career.awardHistory(for: id)
    let position = people[id]?.player.position ?? retired?.athlete.position
    notes += career.priorSeasons(id).reversed().map { career.seasonStatLines($0, at: position).joined(separator: "\n") }
    var entry = Entry(key: key, cells: cells, detail: detail, careerNotes: notes)
    if retired != nil { entry.actions = [Choice("navigate", "Open player file", option: "History/Retired/\(id)")] }
    return entry
}

private func honorRollPage(_ career: Career, path: [Substring]) -> Page {
    let seasons = career.honorSeasons
    guard path.count >= 3, let year = Int(path[2]), let roll = career.honorRoll(year: year) else {
        var page = Page(screen: "History/Honors", title: "All-Pro and Pro Bowl",
                        subtitle: "Chosen from each season's recorded production. Ratings never enter the vote.",
                        columns: ["Season", "First-team All-Pros", "Pro Bowl"])
        page.actions = [Choice("navigate", "League history", option: "History")]
        page.rows = seasons.compactMap { season in
            guard let roll = career.honorRoll(year: season) else { return nil }
            return Entry(key: String(season), cells: [String(season), String(roll.firstTeam.count), String(roll.proBowl.count)],
                         detail: "\(season) honors", actions: [Choice("navigate", "Open season", option: "History/Honors/\(season)")])
        }
        return page
    }
    let team = path.count >= 4 ? HonorTeam.allCases.first { $0.rawValue == path[3] } ?? .firstTeam : .firstTeam
    var page = Page(screen: "History/Honors/\(year)/\(team.rawValue)", title: "\(year) \(team.rawValue)",
                    subtitle: team == .proBowl ? "Each conference's best production at every spot." : "The league's best production at every spot.",
                    columns: ["Spot", "Player", "Club", "Production"])
    page.actions = HonorTeam.allCases.filter { $0 != team }.map { Choice("navigate", $0.rawValue, option: "History/Honors/\(year)/\($0.rawValue)") }
        + [Choice("navigate", "All seasons", option: "History/Honors")]
    page.rows = roll.team(team).map { pick in
        let club = career.clubs.indices.contains(pick.club) ? career.clubs[pick.club].name : "Club unrecorded"
        var row = playerFileEntry(career, player: pick.player, key: pick.id,
                                  cells: [pick.slot.rawValue, pick.name, club, String(format: "%.1f", pick.score)],
                                  detail: "\(year) \(team.rawValue) · \(pick.slot.rawValue) · \(pick.name)")
        row.clubID = pick.club
        return row
    }
    return page
}

private func hallOfFamePage(_ career: Career, path: [Substring]) -> Page {
    let votes = career.hallOfFame ?? []
    if path.count >= 3, let year = Int(path[2]), let vote = votes.first(where: { $0.year == year }) {
        var page = Page(screen: "History/Hall of Fame/\(year)", title: "\(year) Hall of Fame vote",
                        subtitle: vote.inductees.isEmpty ? "No player reached the induction bar." : "\(vote.inductees.count) inducted",
                        columns: ["Vote rank", "Player", "Pos", "Club", "Score"])
        page.actions = [Choice("navigate", "Hall of Fame", option: "History/Hall of Fame")]
        let inducted = Set(vote.inductees.map(\.player))
        page.rows = (vote.finalists + vote.inductees.filter(\.senior)).map { member in
            let club = career.clubs.indices.contains(member.club) ? career.clubs[member.club].name : "Club unrecorded"
            let status = member.senior ? "Senior inductee" : inducted.contains(member.player) ? "Inducted" : "Finalist"
            return playerFileEntry(career, player: member.player, key: "\(year)-\(member.player)",
                                   cells: [member.senior ? "Senior" : String(member.voteRank), member.name,
                                           member.position?.rawValue ?? "", club, String(format: "%.1f", member.resume.score)],
                                   detail: "\(status) · \(member.name)\n\n\(member.resume.summary)")
        }
        return page
    }
    var page = Page(screen: "History/Hall of Fame", title: "Hall of Fame",
                    subtitle: "Voted each season from careers at least \(HallOfFameVote.waitingSeasons) seasons removed. Honors, titles and production only.",
                    columns: ["Class", "Player", "Pos", "Club"])
    page.actions = [Choice("navigate", "League history", option: "History")]
        + votes.reversed().map { Choice("navigate", "\($0.year) vote", option: "History/Hall of Fame/\($0.year)") }
    page.rows = votes.reversed().flatMap { vote in
        vote.inductees.map { member in
            let club = career.clubs.indices.contains(member.club) ? career.clubs[member.club].name : "Club unrecorded"
            return playerFileEntry(career, player: member.player, key: "\(vote.year)-\(member.player)",
                                   cells: [String(vote.year), member.name, member.position?.rawValue ?? "", club],
                                   detail: "Class of \(vote.year) · \(member.name)\n\n\(member.resume.summary)")
        }
    }
    return page
}

private func recordBookPage(_ career: Career, path: [Substring]) -> Page {
    // History/Records/<span>/<category>[/<club>]
    let span = path.count >= 3 ? RecordSpan.allCases.first { $0.rawValue == path[2] } ?? .season : .season
    let category = path.count >= 4 ? RecordCategory.allCases.first { $0.rawValue == path[3] } ?? .passYards : .passYards
    let club = path.count >= 5 ? Int(path[4]).flatMap { career.clubs.indices.contains($0) ? $0 : nil } : nil
    let scope = club.map { career.clubs[$0].name } ?? "League"
    let suffix = club.map { "/\($0)" } ?? ""
    var page = Page(screen: "History/Records/\(span.rawValue)/\(category.rawValue)\(suffix)",
                    title: "\(scope) records · \(span.rawValue) · \(category.rawValue)",
                    subtitle: span != .game ? "Regular seasons on file, the current season included."
                        : [.passTD, .rushTD, .receivingTD].contains(category) ? "Regular-season games filed since touchdowns were counted by type."
                        : "Regular-season games with full league counts on file.",
                    columns: ["Rank", "Player", span == .career ? "Club" : "Season", "Total"])
    page.actions = RecordSpan.allCases.filter { $0 != span }.map {
        Choice("navigate", $0.rawValue, option: "History/Records/\($0.rawValue)/\(category.rawValue)\(suffix)")
    } + RecordCategory.allCases.filter { $0 != category }.map {
        Choice("navigate", $0.rawValue, option: "History/Records/\(span.rawValue)/\($0.rawValue)\(suffix)")
    }
    page.actions.append(club == nil ? Choice("navigate", "Club histories", option: "History/Clubs")
                                    : Choice("navigate", "League records", option: "History/Records/\(span.rawValue)/\(category.rawValue)"))
    page.rows = career.recordBook(category, span: span, club: club).enumerated().map { index, record in
        let team = career.clubs.indices.contains(record.club) ? career.clubs[record.club].name : "Several clubs"
        let when = record.year.map { year in record.week.map { "\(year) · \(Career.weekName($0))" } ?? String(year) } ?? team
        return playerFileEntry(career, player: record.player, key: record.id,
                               cells: [String(index + 1), record.name, when, category.format(record.value)],
                               detail: "\(category.rawValue) · \(category.format(record.value)) · \(record.name) · \(team)")
    }
    if span != .game {
        for (index, record) in career.teamRecords(club: club).enumerated() {
            page.rows.append(Entry(key: "team-\(index)", cells: ["Team", record.title, String(record.year), record.detail],
                                   detail: "\(record.title) · \(career.clubs[record.club].name) · \(record.year) · \(record.detail)",
                                   clubID: record.club))
        }
    }
    return page
}

private func clubHistoryPage(_ career: Career, path: [Substring]) -> Page {
    guard path.count >= 3, let club = Int(path[2]), career.clubs.indices.contains(club) else {
        var page = Page(screen: "History/Clubs", title: "Club histories", subtitle: "Every club's seasons, titles, honors and records.",
                        columns: ["Club", "Titles", "Playoff seasons"])
        page.actions = [Choice("navigate", "League history", option: "History"), Choice("navigate", "Record book", option: "History/Records")]
        page.rows = career.clubs.map { team in
            let seasons = career.clubSeasonHistory(team.id)
            let playoffs = seasons.filter { $0.seed != nil }.count
            return Entry(key: String(team.id), cells: [team.name, String(career.clubChampionships(team.id).count), String(playoffs)],
                         detail: team.name, actions: [Choice("navigate", "Open club history", option: "History/Clubs/\(team.id)")],
                         clubID: team.id)
        }
        return page
    }
    let team = career.clubs[club]
    let titles = career.clubChampionships(club)
    var page = Page(screen: "History/Clubs/\(club)", title: "\(team.name) history",
                    subtitle: titles.isEmpty ? "No championships yet" : "Champions · " + titles.map(String.init).joined(separator: ", "),
                    columns: ["Season", "Record", "Finish", "Head coach"])
    page.identity = ClubIdentity.all[club]
    page.actions = [Choice("navigate", "Club records", option: "History/Records/\(RecordSpan.career.rawValue)/\(RecordCategory.passYards.rawValue)/\(club)"),
                    Choice("navigate", "All clubs", option: "History/Clubs")]
    page.rows = career.clubSeasonHistory(club).map { season in
        let seed = season.seed.map { " · Seed \($0)" } ?? ""
        return Entry(key: "season-\(season.year)", cells: [String(season.year), season.standing.label, season.result, season.coach ?? "Not on file"],
                     detail: "\(season.year) · \(season.standing.label) · Division finish \(season.divisionFinish)\(seed)\n\n\(season.result)",
                     actions: [Choice("navigate", "Open season", option: "History/\(season.year)")], clubID: club)
    }
    for winner in career.clubAwardWinners(club) {
        page.rows.append(playerFileEntry(career, player: winner.player, key: winner.id,
                                         cells: [String(winner.year), winner.award, winner.name, ""],
                                         detail: "\(winner.year) \(winner.award) · \(winner.name)"))
    }
    for member in career.clubHallOfFamers(club) {
        let year = career.hallOfFameInduction(for: member.player) ?? 0
        page.rows.append(playerFileEntry(career, player: member.player, key: "hof-\(member.player)",
                                         cells: [String(year), "Hall of Fame", member.name, member.position?.rawValue ?? ""],
                                         detail: "Hall of Fame class of \(year) · \(member.name)\n\n\(member.resume.summary)"))
    }
    for coach in career.coachRecords(club: club).prefix(5) {
        page.rows.append(Entry(key: "coach-\(coach.coach)", cells: ["Coach", coach.name, coach.record, ""],
                               detail: "\(coach.name) · head coach\n\n\(coach.summary)"))
    }
    for category in [RecordCategory.passYards, .rushYards, .receivingYards, .sacks, .interceptions] {
        guard let leader = career.recordBook(category, span: .career, club: club, limit: 1).first else { continue }
        page.rows.append(playerFileEntry(career, player: leader.player, key: "leader-\(category.rawValue)",
                                         cells: ["Career", category.rawValue, leader.name, category.format(leader.value)],
                                         detail: "Club career leader · \(category.rawValue) · \(leader.name) · \(category.format(leader.value))"))
    }
    return page
}
