import Foundation

public struct ClubReportSection: Identifiable {
    public var id: String { title }
    public let title: String
    public let lines: [String]
}

/// One item of the job interview brief: a short headline and the staff's detail behind it.
public struct InterviewQuestion: Hashable {
    public let headline: String
    public let detail: String
    /// A short label for the kind of call, such as "Renewals" (#493).
    public let topic: String
    public let position: Position
    /// The player the call is about. The observer's read of him goes beside his name.
    public let playerID: Int
    /// The facts behind the call as figures, for a client that shows a row instead of sentences.
    public let figures: String
}

public extension Career {
    func lastSeasonWins(for club: Int) -> Int {
        history.last?.standings.first { $0.id == club }?.wins ?? offices[club].lastWins
    }

    func lastSeasonRecord(for club: Int) -> String {
        if let finish = history.last?.standings.first(where: { $0.id == club }) { return finish.label }
        let wins = offices[club].lastWins
        return wins == 1 ? "1 win" : "\(wins) wins"
    }

    func interviewQuestions(for club: Int) -> [String] {
        interviewBrief(for: club).map(\.detail)
    }

    /// The first roster calls a club's staff expects a new GM to face, most urgent first.
    /// Nothing here is a choice at the interview: the GM makes these calls after he accepts the job.
    func interviewBrief(for club: Int) -> [InterviewQuestion] {
        guard let m = market else { return [] }
        let team = clubs[club]
        var candidates: [(urgency: Int, topic: String, position: Position, detail: String, player: Int, figures: String)] = []
        let capRoom = m.capRoom(for: team)
        let cap = m.adjustedCap(for: club)
        if capRoom < cap / 10,
           let largest = team.players.max(by: { (m.contracts[$0.id]?.current ?? 0) < (m.contracts[$1.id]?.current ?? 0) }),
           let deal = m.contracts[largest.id], deal.current > 0 {
            let room = String(format: "$%.1fM", Double(capRoom) / 1000)
            let hit = String(format: "$%.1fM", Double(deal.current) / 1000)
            candidates.append((90 + max(0, 10 - capRoom * 100 / cap), "payroll", largest.position,
                               "The club has \(room) in cap room. Its largest commitment is \(largest.position.rawValue) \(largest.name) at \(hit) this year.",
                               largest.id, "\(room) cap room · his cap hit \(hit)"))
        }
        for pos in Position.allCases {
            let depth = team.depth(at: pos)
            let jobs = pos.startingJobs(in: team.plan)
            let starters = Array(depth.prefix(jobs))
            let reserves = depth.dropFirst(jobs)
            let expiring = starters.filter { (m.contracts[$0.id]?.years ?? 0) <= 1 && m.extensions[$0.id] == nil }
            // The club's staff read decides which players the report names. Their hidden overalls stay hidden.
            if let lead = expiring.max(by: { staffGrade(of: $0, for: club) < staffGrade(of: $1, for: club) }), expiring.count > 1 {
                let controlled = reserves.filter { (m.contracts[$0.id]?.years ?? 0) >= 2 }.count
                let goal = expiring.map(\.name).joined(separator: " and ")
                let payroll = expiring.reduce(0) { $0 + (m.contracts[$1.id]?.current ?? 0) }
                let pressure = min(10, max(0, payroll - capRoom / 4) / 1000)
                let urgency = 64 + expiring.count * 7 + staffGrade(of: lead, for: club) / 5 + pressure - min(4, controlled) * 2
                candidates.append((urgency, "renewals", pos,
                    "\(goal) are approaching free agency at \(pos.rawValue). \(controlled) reserves at that position have at least two years under contract.",
                    lead.id, "\(expiring.count) \(pos.rawValue) starters expiring · \(controlled) reserves signed 2+ years"))
            }
            if let hurt = starters.max(by: { $0.weeksOut < $1.weeksOut }), hurt.weeksOut > 0 {
                let healthy = depth.filter { $0.weeksOut == 0 }
                if healthy.count <= jobs {
                    let cover = healthy.first.map { "\($0.name) leads the available group." } ?? "There is no healthy player at the position."
                    candidates.append((91 + min(8, hurt.weeksOut), "injury", pos,
                        "\(pos.rawValue) \(hurt.name) is projected to miss \(hurt.weeksOut) weeks. \(cover)",
                        hurt.id, "Out \(hurt.weeksOut) weeks · \(healthy.count) healthy at \(pos.rawValue)"))
                }
            }
            if let starter = starters.filter({ $0.age >= 29 }).max(by: { $0.age < $1.age }),
               let young = reserves.filter({ $0.age <= 25 }).max(by: { staffGrade(of: $0, for: club) < staffGrade(of: $1, for: club) }) {
                let starterGrade = staffGrade(of: starter, for: club), successorGrade = staffGrade(of: young, for: club)
                let gap = starterGrade - successorGrade
                if gap <= 12 {
                    candidates.append((63 + (starter.age - young.age) + max(0, 12 - abs(gap)), "succession", pos,
                        "\(pos.rawValue) \(starter.name), \(starter.age), starts ahead of \(young.name), \(young.age). The club's staff grades them \(starterGrade) and \(successorGrade).",
                        starter.id, "Age \(starter.age) · backup is \(young.age), staff grade \(successorGrade)"))
                }
            }
            if let young = starters.filter({ $0.age <= 24 && (m.contracts[$0.id]?.years ?? 0) >= 2 })
                .max(by: { staffGrade(of: $0, for: club) < staffGrade(of: $1, for: club) }) {
                let grade = staffGrade(of: young, for: club)
                if grade >= 75 {
                    let years = m.contracts[young.id]!.years
                    let role = PlayerRole.preferred(at: pos, in: team.plan)
                    candidates.append((grade - max(0, young.age - 21) + min(4, years), "young starter", pos,
                        "\(young.name), \(young.age), already holds a starting \(pos.rawValue) job with \(years) years of team control. His staff grade is \(grade). The coaches see him in the \(role.name.lowercased()) role.",
                        young.id, "Age \(young.age) · \(years) years of team control · \(role.name)"))
                }
            }
        }
        let ranked = candidates.sorted { a, b in a.urgency == b.urgency ? a.detail < b.detail : a.urgency > b.urgency }
        guard let first = ranked.first else { return [] }
        let second = ranked.first { $0.topic != first.topic && $0.position != first.position }
        return ([first] + (second.map { [$0] } ?? [])).map {
            InterviewQuestion(headline: Self.interviewHeadline(topic: $0.topic, position: $0.position), detail: $0.detail,
                              topic: $0.topic == "young starter" ? "Young starter" : $0.topic.capitalized,
                              position: $0.position, playerID: $0.player, figures: $0.figures)
        }
    }

    private static func interviewHeadline(topic: String, position: Position) -> String {
        switch topic {
        case "payroll": return "Tight payroll: what to keep?"
        case "renewals": return "Expiring \(position.rawValue) starters: re-sign or replace?"
        case "injury": return "Injured \(position.rawValue) starter: who covers?"
        case "succession": return "Aging \(position.rawValue) starter: when to hand over?"
        case "young starter": return "Young \(position.rawValue) starter: build around him?"
        default: return "What to do at \(position.rawValue)?"
        }
    }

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
        playerMoves(id, limit: limit, checkingCancellation: {})
    }

    func playerMoves(_ id: Int, limit: Int = 10, checkingCancellation: () throws -> Void) rethrows -> [String] {
        try checkingCancellation()
        return try market?.recentMoves(limit: limit, checkingCancellation: checkingCancellation) {
            $0.playerIDs?.contains(id) == true
        } ?? []
    }

    func rosterMoves(for ids: Set<Int>, limit: Int = 6) -> [Int: [String]] {
        guard let market, limit > 0 else { return [:] }
        var pending = ids, moves: [Int: [String]] = [:]
        for year in market.transactionYears.sorted(by: >) {
            for entry in (market.transactions(in: year) ?? []).reversed() {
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
        clubReport(id, checkingCancellation: {})
    }

    func clubReport(_ id: Int, checkingCancellation: () throws -> Void) rethrows -> [ClubReportSection] {
        try checkingCancellation()
        let club = clubs[id], office = offices[id]
        var sections: [ClubReportSection] = []
        func add(_ title: String, _ lines: [String]) {
            if !lines.isEmpty { sections.append(ClubReportSection(title: title, lines: lines)) }
        }
        let coach = staffMember(.head, club: id)?.name ?? office.coach
        add("Front office", ["\(office.mandate) · \(lastSeasonWins(for: id)) wins last season",
                             "\(coach) · \(club.plan.offense.rawValue) / \(club.plan.defense.rawValue)",
                             "Home stadium · \(StadiumRoof.of(club: id).label)"])
        add("Opening depth chart", openingDepthHeadlines(for: id).map(openingDepthNote))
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
                "Week \($0.week) · \(clubs[$0.away].name) at \(clubs[$0.home].name) · \(StadiumRoof.of(club: $0.home).label)"
            })
        }
        // The GM's screens name each player with the GM club's overall (#260).
        func named(_ p: Athlete) -> String { userClub.map { inlineNameWithOverall(p, observer: $0) } ?? p.name }
        let injured = club.players.filter { $0.weeksOut > 0 } + (market?.reserves?.injured[id] ?? [])
        let cover = injured.sorted { $0.weeksOut > $1.weeksOut }.map { p -> String in
            let backup = club.depth(at: p.position).first { $0.weeksOut == 0 && $0.id != p.id }
            return "\(p.position.rawValue) \(named(p)) · \(p.weeksOut == 0 ? "cleared on IR" : "out \(p.weeksOut) wk"). " +
                (backup.map { "\(named($0)) leads the healthy depth." } ?? "No healthy player at the position.")
        }
        add("Availability", cover.isEmpty ? ["All active players available."] : cover)
        if let m = market {
            func millions(_ value: Int) -> String { String(format: "$%.2fM", Double(value) / 1000) }
            add("Roster and cap", ["\(club.players.count) active players · \(millions(m.capRoom(for: club))) cap room",
                                   "\(millions(m.committed(club, year: 1))) already committed for the following season"])
            let starters = Position.allCases.flatMap { club.depth(at: $0).prefix($0.startingJobs(in: club.plan)) }
            let expiring = starters.filter { (m.contracts[$0.id]?.years ?? 0) <= 1 && m.extensions[$0.id] == nil }
            add("Starters nearing free agency", expiring.map { "\($0.position.rawValue) \(named($0)) · age \($0.age)" })
        }
        let rights = availablePicks(id)
        add("Draft capital", Set(rights.map(\.year)).sorted().map { year in
            let picks = rights.filter { $0.year == year }.sorted { ($0.round, $0.compensatory ?? 0, $0.original) < ($1.round, $1.compensatory ?? 0, $1.original) }
            return "\(year) · " + picks.map { pick in
                let round = "R\(pick.round)" + (pick.compensatory == nil ? "" : " comp")
                return pick.original == id ? round : "\(round) from \(clubs[pick.original].name)"
            }.joined(separator: ", ")
        })
        add("Compensatory picks", compensatoryReport(for: id, named: named))
        let moves = try market?.recentMoves(limit: 8, checkingCancellation: checkingCancellation) { entry in
            if let teams = entry.clubIDs { return teams.contains(id) }
            // Historical transactions held only text. Keep public, named club moves.
            return entry.summary.contains(club.name) && ["traded ", "signed ", "selected ", "chose ", "hired ", "appointed ", "claimed ", "activated ", "released ", "joined ", "extension with", "franchise tag"].contains(where: entry.summary.contains)
        } ?? []
        add("Recent moves", moves)
        return sections
    }
}

private extension LeagueMarket {
    func recentMoves(limit: Int, checkingCancellation: () throws -> Void,
                     matching: (LeagueTransaction) -> Bool) rethrows -> [String] {
        guard limit > 0 else { return [] }
        var result: [String] = []
        for year in transactionYears.sorted(by: >) {
            try checkingCancellation()
            for entry in (transactions(in: year) ?? []).reversed() where matching(entry) {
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
