import Foundation

public enum OpeningDepthBasis: String, Codable { case role, season, preseason, practice }

public struct OpeningDepthDecision: Codable, Equatable {
    public let year, starter, reserve: Int
    public let detail: String
    public var basis: OpeningDepthBasis?
}

private struct OpeningCandidate {
    let player: Athlete
    let previousRank: Int
    let fit: Int
    let seasonFilm, campFilm: Double
    var score: Double { Double(fit) + seasonFilm + campFilm }
}

public extension Career {
    func openingDepthHeadlines(for club: Int) -> [OpeningDepthDecision] {
        let decisions = openingDepthReports?[club] ?? []
        var shown: [OpeningDepthDecision] = []
        var evidence = Set<OpeningDepthBasis>()
        for decision in decisions where evidence.insert(decision.basis ?? .role).inserted {
            shown.append(decision)
            if shown.count == 3 { return shown }
        }
        let starters = Set(shown.map(\.starter))
        shown += decisions.filter { !starters.contains($0.starter) }.prefix(3 - shown.count)
        return shown
    }

    func openingWeekQuarterbackDecision(for player: Athlete, club: Int) -> String? {
        guard week == 1, market?.phase == .season, player.position == .qb else { return nil }
        return openingDepthReports?[club]?.first {
            $0.year == year && $0.basis == .practice && ($0.starter == player.id || $0.reserve == player.id)
        }.map(openingDepthNote)
    }

    /// A depth decision as the GM's screens show it: the two players it names carry the GM club's overall,
    /// exact for its own players and the staff range for others (#260). The filed note is unchanged.
    func openingDepthNote(_ decision: OpeningDepthDecision) -> String {
        guard let observer = userClub else { return decision.detail }
        var note = decision.detail
        for id in [decision.starter, decision.reserve] {
            guard let player = knownAthlete(id), let range = note.range(of: player.name) else { continue }
            note.replaceSubrange(range, with: inlineNameWithOverall(player, observer: observer))
        }
        return note
    }

    /// A league wire line as the GM's screens show it: each player it names carries the GM club's overall (#260).
    /// The filed line is unchanged. A line with no recorded players, or a save with no GM club, shows as filed.
    func wireLine(_ text: String, players ids: [Int]?) -> String {
        guard let observer = userClub else { return text }
        return wireLine(text, players: ids, lookup: knownAthlete) { player in
            inlineNameWithOverall(player, observer: observer)
        }
    }

    /// Format one archived year with one personnel index and one annotation per named player.
    func wireLines(_ entries: [LeagueTransaction]) -> [String] {
        wireLines(entries, checkingCancellation: {})
    }

    internal func wireLines<Entries: Collection>(_ entries: Entries, checkingCancellation: () throws -> Void) rethrows -> [String]
        where Entries.Element == LeagueTransaction {
        try formattedWireLines(entries, summary: { $0.summary }, players: { $0.playerIDs },
                               checkingCancellation: checkingCancellation)
    }

    private func formattedWireLines<Entries: Collection>(_ entries: Entries, summary: (Entries.Element) -> String,
                                                          players ids: (Entries.Element) -> [Int]?,
                                                          checkingCancellation: () throws -> Void) rethrows -> [String] {
        try checkingCancellation()
        guard !entries.isEmpty else { return [] }
        guard let observer = userClub else {
            return try entries.map { entry in
                try checkingCancellation()
                return summary(entry)
            }
        }

        var players: [Int: Athlete] = [:]
        func include(_ group: [Athlete]) {
            for player in group where players[player.id] == nil { players[player.id] = player }
        }
        for club in clubs {
            try checkingCancellation()
            include(club.players)
        }
        if let reserves = market?.reserves {
            for group in reserves.injured.values {
                try checkingCancellation()
                include(group)
            }
            for group in reserves.practice.values {
                try checkingCancellation()
                include(group)
            }
        }
        try checkingCancellation()
        include(market?.freeAgents ?? [])

        var annotations: [Int: String] = [:]
        return try entries.map { entry in
            try checkingCancellation()
            return wireLine(summary(entry), players: ids(entry), lookup: { players[$0] }) { player in
                if let annotation = annotations[player.id] { return annotation }
                let annotation = inlineNameWithOverall(player, observer: observer)
                annotations[player.id] = annotation
                return annotation
            }
        }
    }

    private func wireLine(_ text: String, players ids: [Int]?, lookup: (Int) -> Athlete?,
                          annotate: (Athlete) -> String) -> String {
        guard let ids else { return text }
        var line = text
        for id in ids {
            guard let player = lookup(id), let range = line.range(of: player.name),
                  !line[range.upperBound...].hasPrefix(" (") else { continue }
            line.replaceSubrange(range, with: annotate(player))
        }
        return line
    }

    func wireLine(_ entry: LeagueTransaction) -> String { wireLine(entry.summary, players: entry.playerIDs) }

    /// The briefing's wire lines with their players named as `wireLine` does. A briefing line carries no player
    /// ids, so it borrows those the season's transaction file recorded for the same text.
    var briefingWire: [String] { briefingWire(limit: nil) }

    func briefingWire(limit: Int?) -> [String] {
        guard let m = market else { return [] }
        let news = m.briefingNews
        let shown = limit.map { news.suffix(max(0, $0)) } ?? news[...]
        guard !shown.isEmpty, userClub != nil else { return Array(shown) }

        let summaries = Set(shown)
        var filed: [String: [Int]] = [:]
        for entry in m.transactions(in: m.newsYear ?? year) ?? [] where summaries.contains(entry.summary) {
            if let ids = entry.playerIDs { filed[entry.summary] = ids }
        }
        guard !filed.isEmpty else { return Array(shown) }
        return formattedWireLines(shown, summary: { $0 }, players: { filed[$0] }, checkingCancellation: {})
    }

    /// A player on any roster, reserve list or the open market.
    internal func knownAthlete(_ id: Int) -> Athlete? {
        if let player = clubs.lazy.flatMap(\.players).first(where: { $0.id == id }) { return player }
        if let reserves = market?.reserves {
            let held = reserves.injured.values.flatMap { $0 } + reserves.practice.values.flatMap { $0 }
            if let player = held.first(where: { $0.id == id }) { return player }
        }
        return market?.freeAgents.first { $0.id == id }
    }

    func openingDepthFile(for player: Athlete, club: Int, with context: [String] = []) -> [String] {
        guard let decision = openingDepthReports?[club]?.first(where: { $0.starter == player.id || $0.reserve == player.id }) else { return context }
        let leadsFile = openingWeekQuarterbackDecision(for: player, club: club) != nil
        let note = openingDepthNote(decision)
        let notes = leadsFile ? [note] + context : context + [note]
        guard year == decision.year, let statistics = teamStatistics?[club],
              market?.phase == .season || market?.phase == .review else { return notes }
        let line = statistics[player.id] ?? PlayerLine()
        var usage = "\(year) with \(clubs[club].name) · \(line.snaps) snaps, \(line.specialSnaps ?? 0) on special teams."
        if player.position == .qb {
            usage += " \(line.completions) completions on \(line.attempts) attempts for \(line.passYards) yards."
        }
        return notes + [usage]
    }
}

extension Career {
    /// The GM can use the coach's view of current competition before making a spring offer.
    public func scoutedContractValue(of player: Athlete, for club: Int, releasing: Int? = nil,
                                     extensionMarket: LeagueMarket? = nil) -> Valuation {
        var value = evaluation(of: player, for: club, releasing: releasing, extensionMarket: extensionMarket)
        guard extensionMarket == nil, let view = coachPreference(for: player, club: club, value: value, releasing: releasing) else {
            return value
        }
        value.preferredIncumbent = view.incumbent
        return value
    }

    /// A rival prices a spring free agent at the workload its own coach's opening ranking gives him.
    /// If the coach would start signed incumbents ahead of him, the bid buys that reserve role.
    func springBidValuation(of player: Athlete, for club: Int, includesReport: Bool = true) -> Valuation {
        func quote(workload: Double? = nil) -> Valuation {
            includesReport ? evaluation(of: player, for: club, workload: workload)
                : springClubValuation(of: player, for: club, workload: workload)
        }
        let value = quote()
        guard let view = coachPreference(for: player, club: club, value: value, releasing: nil) else { return value }
        var priced = quote(workload: view.workload)
        priced.preferredIncumbent = view.incumbent
        return priced
    }

    /// The signed incumbent the coach would start ahead of a projected spring starter, and the workload the
    /// coach's ranking leaves him. It uses the club's staff reads and film on file before the bid.
    private func coachPreference(for player: Athlete, club: Int, value: Valuation, releasing: Int?)
        -> (incumbent: Athlete, workload: Double)? {
        guard let market, market.phase == .freeAgency, value.expectedRole >= 0.80,
              player.position != .k, player.position != .p,
              market.freeAgents.contains(where: { $0.id == player.id }) else { return nil }
        var team = clubs[club].includingInjuredReserve(market.reserves) { staffGrade(of: $0, for: club) }
        team.players.removeAll { $0.position != player.position || $0.id == releasing || $0.id == player.id }
        team.players.append(player)
        let recovery = MedicalCalendar.beforeContract(phase: .freeAgency, week: week, played: completedPreseasonGames, offset: 0)
        for i in team.players.indices where team.players[i].weeksOut > 0 {
            team.players[i].weeksOut = max(0, team.players[i].weeksOut - recovery)
        }
        let ranked = rankedOpeningCandidates(in: team, at: player.position, previousSeason: market.lastSeason)
            .filter { $0.player.weeksOut == 0 }
        let seats = player.position.startingJobs(in: team.plan)
        guard let rank = ranked.firstIndex(where: { $0.player.id == player.id }), rank >= seats,
              let incumbent = ranked.prefix(seats).last else { return nil }
        // The contract review's depth rule, read from the coach's ranking: every starting job is ahead
        // of him, and his gap to the last starter sets how much work remains.
        let gap = ranked[rank].score - incumbent.score
        return (incumbent.player, min(1, max(0.15, 0.83 + gap * 0.032 - 0.25)))
    }

    /// Names the coach's preferred incumbent with the observing club's scouted overall.
    public func coachPreferenceLine(_ value: Valuation, observer: Int) -> String? {
        value.preferredIncumbent.map { "Coach leans toward " + nameWithOverall($0, observer: observer) }
    }

    private func rankedOpeningCandidates(in team: GameClub, at position: Position,
                                         previousSeason: [Int: PlayerLine]) -> [OpeningCandidate] {
        openingCandidates(in: team, at: position, previousSeason: previousSeason).sorted {
            $0.score == $1.score ? $0.previousRank < $1.previousRank : $0.score > $1.score
        }
    }

    private func openingCandidates(in team: GameClub, at position: Position,
                                   previousSeason: [Int: PlayerLine]) -> [OpeningCandidate] {
        let role = PlayerRole.preferred(at: position, in: team.plan)
        return team.depth(at: position).enumerated().map { rank, player in
            let last = previousSeason[player.id], camp = preseasonStatistics?[player.id]
            // The staff report already weighs his game, preseason and practice film, and knows last season's roster.
            let read = personnelRead(of: player, by: team.id)
            let campFilm = position == .k ? camp?.campPlacekickAdjustment ?? 0 : CampDepth.positionFilm(camp)
            return OpeningCandidate(player: player, previousRank: rank,
                                    fit: role.estimate(player, baseline: read.grade, read: read.skills),
                                    seasonFilm: CampDepth.positionFilm(last) * 0.8, campFilm: campFilm * 0.55)
        }
    }

    /// The second end plays mostly in two-tight-end personnel, beside the lead end (#305). With a choice of healthy
    /// ends behind the lead, the staff names the one who best fills the job the lead does not, by its own exact read.
    private func pairingTightEnds(_ ranked: [OpeningCandidate], in team: GameClub) -> [OpeningCandidate] {
        let available = ranked.filter { $0.player.weeksOut == 0 }
        guard available.count >= 3, let lead = available.first else { return ranked }
        let partner = TightEndPair.partnerRole(beside: lead.player, read: staffSkills(of: lead.player, for: team.id))
        func score(_ candidate: OpeningCandidate) -> Double {
            let fit = partner.estimate(candidate.player, baseline: staffGrade(of: candidate.player, for: team.id),
                                       read: staffSkills(of: candidate.player, for: team.id))
            return Double(fit) + candidate.seasonFilm + candidate.campFilm
        }
        let second = available.dropFirst().max { a, b in
            let x = score(a), y = score(b)
            return x == y ? a.score < b.score : x < y
        }!
        var order = ranked.filter { $0.player.id != second.player.id }
        let after = order.firstIndex { $0.player.id == lead.player.id }! + 1
        order.insert(second, at: after)
        return order
    }

    func setRivalOpeningDepth(_ team: inout GameClub, previousSeason: [Int: PlayerLine]) -> [OpeningDepthDecision] {
        var reports: [(margin: Double, decision: OpeningDepthDecision)] = []
        for pos in Position.allCases {
            let slots = team.players.indices.filter { team.players[$0].position == pos }
            let seats = pos.startingJobs(in: team.plan)
            guard slots.count >= 2 else { continue }
            let role = PlayerRole.preferred(at: pos, in: team.plan)
            var ranked = rankedOpeningCandidates(in: team, at: pos, previousSeason: previousSeason)
            if pos == .te { ranked = pairingTightEnds(ranked, in: team) }
            for (index, candidate) in zip(slots, ranked) { team.players[index] = candidate.player }
            let available = ranked.filter { $0.player.weeksOut == 0 }
            let previous = Set(available.sorted { $0.previousRank < $1.previousRank }.prefix(seats).map(\.player.id))
            let promoted = available.prefix(seats).filter { !previous.contains($0.player.id) }
            let displaced = available.dropFirst(seats).filter { previous.contains($0.player.id) }
            for (first, other) in zip(promoted, displaced) {
                let fit = Double(first.fit - other.fit), regular = first.seasonFilm - other.seasonFilm, camp = first.campFilm - other.campFilm
                let reason: String, basis: OpeningDepthBasis
                if camp > max(regular, fit) {
                    basis = .preseason
                    reason = fit + regular <= 0 ? "Preseason work at the position put him ahead." : "Preseason work at the position gave him his clearest edge."
                } else if regular > fit {
                    basis = .season
                    reason = "Last season's work at the position carried the most weight in the decision."
                } else {
                    basis = .role
                    reason = "The staff preferred him for the \(role.name.lowercased()) assignment."
                }
                var detail = "\(year + 1) · \(pos.rawValue) · \(first.player.name) earned a starting job ahead of \(other.player.name). \(reason)"
                if basis != .role {
                    let evidence = basis == .season ? previousSeason : preseasonStatistics ?? [:]
                    for candidate in [first, other] {
                        let line = evidence[candidate.player.id]
                        let record: String
                        if [.cb, .s, .lb].contains(pos), let firstReads = line?.film?.firstReadWindowSummary {
                            record = firstReads
                        } else { record = line?.boxSummary ?? "No recorded snaps" }
                        detail += " \(candidate.player.name) · \(record)."
                    }
                }
                reports.append((first.score - other.score, OpeningDepthDecision(year: year + 1,
                    starter: first.player.id, reserve: other.player.id, detail: detail, basis: basis)))
            }
        }
        return reports.sorted {
            $0.margin == $1.margin ? $0.decision.starter < $1.decision.starter : $0.margin > $1.margin
        }.map(\.decision)
    }
}

extension Career {
    /// Evaluate close QB competitions after every club has its opening protection and receivers in place.
    mutating func finishRivalQuarterbackCompetitions() {
        let opening = self
        for team in opening.clubs where team.id != opening.userClub {
            guard let decision = opening.quarterbackPracticeDecision(for: team) else { continue }
            let seats = team.players.indices.filter { team.players[$0].position == .qb && team.players[$0].weeksOut == 0 }
            var passers = seats.map { team.players[$0] }
            guard let index = passers.firstIndex(where: { $0.id == decision.starter }) else { continue }
            let selected = passers.remove(at: index)
            passers.insert(selected, at: 0)
            for (seat, player) in zip(seats, passers) { clubs[team.id].players[seat] = player }

            // There can be only one final explanation for this club's opening quarterback.
            let passersOnRoster = Set(team.depth(at: .qb).map(\.id))
            let rest = (openingDepthReports?[team.id] ?? []).filter { !passersOnRoster.contains($0.starter) }
            if openingDepthReports == nil { openingDepthReports = [:] }
            openingDepthReports?[team.id] = [decision] + rest
        }
    }

    private func quarterbackPracticeDecision(for team: GameClub) -> OpeningDepthDecision? {
        let healthy = openingCandidates(in: team, at: .qb, previousSeason: market?.lastSeason ?? [:])
            .filter { $0.player.weeksOut == 0 }
        guard let incumbent = healthy.first else { return nil }
        // Spend first-team practice reps on candidates within one broad scouting grade of QB1.
        let challengers = healthy.dropFirst().filter { incumbent.score - $0.score <= 8 }
        guard !challengers.isEmpty else { return nil }
        let practice = passingEnvironment(for: team.id)
        guard let initial = practice.rosterProjection(for: incumbent.player.id) else { return nil }
        var winner: (Athlete, PassingProjection)?
        for candidate in challengers {
            guard let read = practice.rosterProjection(for: candidate.player.id),
                  read.turnoverAdjustedPracticeYards - initial.turnoverAdjustedPracticeYards >= 0.75 else { continue }
            if read.turnoverAdjustedPracticeYards > (winner?.1.turnoverAdjustedPracticeYards ?? -.infinity) {
                winner = (candidate.player, read)
            }
        }
        guard let (passer, reading) = winner else { return nil }
        let report = "\(year) · \(passer.name) won QB1 over \(incumbent.player.name). Same practice calls · " +
                     reading.campComparison(with: initial)
        return OpeningDepthDecision(year: year, starter: passer.id, reserve: incumbent.player.id, detail: report, basis: .practice)
    }
}
