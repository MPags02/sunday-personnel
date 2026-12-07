import Foundation

private struct MatchupColumns {
    let first, second: String
    let players: (PlayEvent) -> (Int?, Int?)

    init?(_ stat: BoxStat?) {
        switch stat {
        case .passesDefended:
            (first, second) = ("Target", "Defender")
            players = { ($0.targetID, $0.pass?.breakupByID ?? $0.defenderID) }
        case .progressions:
            (first, second) = ("First read", "Second read")
            players = { ($0.firstReadID, $0.pass?.secondRead?.receiverID) }
        case .deepSafety:
            (first, second) = ("First read", "Deep safety")
            players = { ($0.firstReadID, $0.pass?.deepSafetyID) }
        case .checkdowns:
            (first, second) = ("Target", "In coverage")
            players = { ($0.targetID, $0.pass?.outletCoverage?.defenderID) }
        case .pressured, .sacks:
            (first, second) = ("Quarterback", "Pressure")
            players = { ($0.passerID, $0.chartedPressureRusherID) }
        case .pickups:
            (first, second) = ("Extra blocker", "Pickup opponent")
            players = { ($0.pass?.pickup?.playerID, $0.pickupOpponentID) }
        default: return nil
        }
    }
}

func gameFilmRow(_ play: PlayEvent, in career: Career, name: (Int) -> String,
                 focus: BoxStat? = nil, staffReview: String? = nil, finalChance: Bool = false) -> Entry {
    let columns = MatchupColumns(focus)
    let film = play.film(name: name, focus: focus, staffReview: staffReview, clubName: { career.clubs[$0].name },
                         returnDistanceInColumn: columns == nil, finalChance: finalChance)
    let club = career.clubs[play.filmClubID].name
    let result = staffReview == nil || finalChance ? film.result : "Staff film · " + film.result
    let detail = ["\(play.filmSituation) · \(club)"] + film.credits.map(\.line)
    var cells = [play.filmClock, club, result, play.filmYards]
    if let columns {
        let (first, second) = columns.players(play)
        cells = [play.filmClock, first.map(name) ?? "None", result, second.map(name) ?? "None"]
    }
    return Entry(key: String(play.id), cells: cells,
                 detail: detail.joined(separator: "\n"), snapChart: film.chart.map(\.line))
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
        var plays: [PlayEvent] = []
        var playerSnaps: [PlayerGameSnap]?
        var focus: BoxStat?
        if path[2] == "stat", let stat = BoxStat(rawValue: String(path[3])) {
            focus = stat
            page.title = "\(team.name) · \(stat.title)"
            plays = game.events.filter { stat.contribution($0, for: club) != nil }
        } else if ["player", "sacks", "allowed"].contains(String(path[2])), let player = Int(path[3]), game.participants(for: club).contains(player) {
            page.title = people[player]?.player.name ?? career.priorSeasons(player).last?.name ?? "Player \(player)"
            if path[2] == "sacks" {
                page.title += " · Sacks taken"
                focus = .sacks
                plays = game.events.filter { $0.isSackTaken(by: player) }
            } else if path[2] == "allowed" {
                page.title += " · Sacks allowed"
                focus = .sacks
                plays = game.events.filter { $0.sackAllowedBy == player }
            } else { playerSnaps = game.snaps(for: player) }
        }
        page.columns = ["Quarter", "Club", "Result", "Yards"]
        if let columns = MatchupColumns(focus) { page.columns = ["Time", columns.first, "Result", columns.second] }
        let name = career.filmNameLookup()
        if let playerSnaps {
            page.rows = playerSnaps.map { snap in
                guard let attempt = snap.conversion else { return gameFilmRow(snap.play, in: career, name: name) }
                let club = career.clubs[attempt.participantClub].name
                let opponent = attempt.participantClub == attempt.tryingClub ? "" : "\nTry by " + career.clubs[attempt.tryingClub].name
                return Entry(key: snap.id, cells: [snap.clock, club, "\(attempt.result) · \(attempt.role)", ""],
                             detail: "\(snap.clock) · \(club)\n\(attempt.result) · \(attempt.role)" + opponent)
            }
        } else { page.rows = plays.map { gameFilmRow($0, in: career, name: name, focus: focus) } }
        page.actions = [Choice("navigate", "Back to box score", option: base)]
        return page
    }
    page.actions = [Choice("navigate", "View \(career.clubs[other].name)", option: "Box/\(other)"),
                    Choice("navigate", "All plays", option: "Film")]
    for stat in BoxStat.allCases {
        if stat == .passesDefended && game.chartsPassBreakups != true { continue }
        let values = game.events.compactMap { stat.contribution($0, for: club) }
        let count = values.count
        if (stat == .onside || stat == .progressions) && count == 0 { continue }
        let total = values.reduce(0, +)
        let row = Entry(key: "stat-\(stat.rawValue)", cells: [stat.title, String(total), ""],
                        detail: "\(stat.title) · \(total)\n\n\(team.name) · \(count) contributing \(count == 1 ? "play" : "plays")",
                        actions: count == 0 ? [] : [Choice("navigate", "Watch contributing plays", option: "\(base)/stat/\(stat.rawValue)")])
        page.rows.append(row)
    }
    // The head coach's game management, read from the plays already on the page (#489).
    let decisions = game.coachDecisions(for: club)
    page.rows.append(Entry(key: "coach-decisions",
                           cells: ["Coach's decisions", "\(decisions.wentForIt) of \(decisions.fourthDowns) fourth downs", ""],
                           detail: "Coach's decisions · \(team.name)\n\n\(decisions.fourthDownLine)\n\(decisions.timeoutLine)"))
    var leadingPasser: (id: Int, name: String, dropbacks: Int)?
    for id in game.participants(for: club) {
        guard let line = game.players[id] else { continue }
        let person = people[id]?.player
        let archive = person == nil ? career.priorSeasons(id).last : nil
        let name = person?.name ?? archive?.name ?? "Player \(id)"
        let dropbacks = line.attempts + line.sacksTaken
        if (person?.position ?? archive?.position) == .qb, dropbacks > (leadingPasser?.dropbacks ?? 0) {
            leadingPasser = (id, name, dropbacks)
        }
        let card = person.map {
            PlayerCardFace($0, career: career.id, affiliation: team.name, edition: "Game film",
                           grade: String(line.snaps), gradeLabel: "Game snaps", context: $0.position.rawValue,
                           contextLabel: "Position", away: club == game.awayID)
        }
        var actions = [Choice("navigate", "Watch player snaps", option: "\(base)/player/\(id)")]
        if line.sacksTaken > 0 {
            actions.append(Choice("navigate", "Watch sacks taken", option: "\(base)/sacks/\(id)"))
        }
        if (line.sacksAllowed ?? 0) > 0 {
            actions.insert(Choice("navigate", "Watch sacks allowed", option: "\(base)/allowed/\(id)"), at: 0)
        }
        let position = person?.position ?? archive?.position
        let headline = line.headline(at: position)
        page.rows.append(Entry(key: String(id), cells: [name, headline, position?.rawValue ?? ""],
                               detail: headline, actions: actions, card: card, additionalStats: line.supportingFacts(at: position)))
    }
    if game.scoringSummary != nil { page.actions.insert(Choice("navigate", "Scoring plays", option: "Scoring plays"), at: 0) }
    if let passer = leadingPasser {
        var shortcut = Choice("focus", "QB line · \(passer.name)", option: base)
        shortcut.focusKey = String(passer.id)
        page.actions.append(shortcut)
    }
    return page
}
