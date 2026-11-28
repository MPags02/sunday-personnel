import Foundation

public struct ClubReportSection: Identifiable {
    public var id: String { title }
    public let title: String
    public let lines: [String]
}

public extension Career {
    func playerAffiliation(_ player: Int) -> (club: Int?, status: String?, retired: Bool) {
        if let team = clubs.first(where: { $0.players.contains { $0.id == player } }) { return (team.id, nil, false) }
        if let lists = market?.reserves {
            if let id = lists.injured.first(where: { $0.value.contains { $0.id == player } })?.key { return (id, "Injured reserve", false) }
            if let id = lists.practice.first(where: { $0.value.contains { $0.id == player } })?.key { return (id, "Practice squad", false) }
            if let claim = lists.waivers.first(where: { $0.id == player }) { return (claim.formerClub, "On waivers", false) }
        }
        if let retired = retirees?.last(where: { $0.id == player }) {
            return (clubs.indices.contains(retired.clubID) ? retired.clubID : nil, "Retired \(retired.year)", true)
        }
        return (nil, nil, false)
    }

    /// Names can repeat within a league. Only attributed transactions belong to
    /// an individual player's history. Old archives still retain their original wire.
    func playerMoves(_ id: Int, limit: Int = 10) -> [String] {
        market?.recentMoves(limit: limit) { $0.playerIDs?.contains(id) == true } ?? []
    }

    func rosterMoves(for ids: Set<Int>, limit: Int = 6) -> [Int: [String]] {
        guard let seasons = market?.transactionSeasons, limit > 0 else { return [:] }
        var pending = ids, moves: [Int: [String]] = [:]
        for year in seasons.keys.sorted(by: >) {
            for entry in (seasons[year] ?? []).reversed() {
                for id in entry.playerIDs ?? [] where pending.contains(id) {
                    moves[id, default: []].append(entry.dated(year))
                    if moves[id]!.count == limit { pending.remove(id) }
                }
                if pending.isEmpty { return moves }
            }
        }
        return moves
    }

    func clubReport(_ id: Int) -> [ClubReportSection] {
        let club = clubs[id], office = offices[id]
        var sections: [ClubReportSection] = []
        func add(_ title: String, _ lines: [String]) {
            if !lines.isEmpty { sections.append(ClubReportSection(title: title, lines: lines)) }
        }
        let coach = staffMember(.head, club: id)?.name ?? office.coach
        add("Front office", ["\(office.mandate) · \(office.lastWins) wins last season",
                             "\(coach) · \(club.plan.offense.rawValue) / \(club.plan.defense.rawValue)"])
        let matches = schedule.filter { $0.includes(id) }
        let recent = matches.filter(\.played).suffix(4).reversed().map { fixture -> String in
            let home = fixture.home == id, scored = home ? fixture.homeScore! : fixture.awayScore!
            let allowed = home ? fixture.awayScore! : fixture.homeScore!
            let result = scored == allowed ? "T" : scored > allowed ? "W" : "L"
            return "Week \(fixture.week) · \(result) \(scored)–\(allowed) \(home ? "vs." : "at") \(clubs[home ? fixture.away : fixture.home].name)"
        }
        add("Recent results", recent)
        if let user = userClub, user != id {
            add("Meetings with your club", matches.filter { !$0.played && $0.includes(user) }.map {
                "Week \($0.week) · \(clubs[$0.away].name) at \(clubs[$0.home].name)"
            })
        }
        let injured = club.players.filter { $0.weeksOut > 0 } + (market?.reserves?.injured[id] ?? [])
        let cover = injured.sorted { $0.weeksOut > $1.weeksOut }.map { p -> String in
            let backup = club.depth(at: p.position).first { $0.weeksOut == 0 && $0.id != p.id }
            return "\(p.position.rawValue) \(p.name) · \(p.weeksOut == 0 ? "cleared on IR" : "out \(p.weeksOut) wk"). " +
                (backup.map { "\($0.name) leads the healthy depth." } ?? "No healthy player at the position.")
        }
        add("Availability", cover.isEmpty ? ["All active players available."] : cover)
        if let m = market {
            func millions(_ value: Int) -> String { String(format: "$%.2fM", Double(value) / 1000) }
            add("Roster and cap", ["\(club.players.count) active players · \(millions(m.cap - m.committed(club))) cap room",
                                   "\(millions(m.committed(club, year: 1))) already committed for the following season"])
            let starters = Position.allCases.flatMap { club.depth(at: $0).prefix($0.startingJobs) }
            let expiring = starters.filter { (m.contracts[$0.id]?.years ?? 0) <= 1 && m.extensions[$0.id] == nil }
            add("Starters nearing free agency", expiring.map { "\($0.position.rawValue) \($0.name) · age \($0.age)" })
        }
        let rights = availablePicks(id)
        add("Draft capital", Set(rights.map(\.year)).sorted().map { year in
            let picks = rights.filter { $0.year == year }.sorted { ($0.round, $0.original) < ($1.round, $1.original) }
            return "\(year) · " + picks.map { $0.original == id ? "R\($0.round)" : "R\($0.round) from \(clubs[$0.original].name)" }.joined(separator: ", ")
        })
        let moves = market?.recentMoves(limit: 8) { entry in
            if let teams = entry.clubIDs { return teams.contains(id) }
            // Historical transactions held only text. Keep public, named club moves.
            return entry.summary.contains(club.name) && ["traded ", "signed ", "selected ", "chose ", "hired ", "appointed ", "claimed ", "activated ", "released ", "joined ", "extension with", "franchise tag"].contains(where: entry.summary.contains)
        } ?? []
        add("Recent moves", moves)
        return sections
    }
}

private extension LeagueMarket {
    func recentMoves(limit: Int, matching: (LeagueTransaction) -> Bool) -> [String] {
        guard limit > 0, let seasons = transactionSeasons else { return [] }
        var result: [String] = []
        for year in seasons.keys.sorted(by: >) {
            for entry in (seasons[year] ?? []).reversed() where matching(entry) {
                result.append(entry.dated(year))
                if result.count >= limit { return result }
            }
        }
        return result
    }
}

private extension LeagueTransaction {
    func dated(_ year: Int) -> String {
        let stage = phase == .season ? "Week \(week)" : phase.rawValue
        return "\(year) · \(stage) · \(summary)"
    }
}
