import Foundation

public struct PlayerSeason: Equatable, Codable, Identifiable {
    public var id: Int { year }
    public let year, club: Int
    public let line: PlayerLine
    public var name: String?
    public var position: Position?
    public var grade: Int?
    // Condition on the field that season. Each club still has to assess that film.
    // Older saves contain only the historical observer's private grade.
    var abilityOnFilm: Int?
    public var splits: [Int: PlayerLine]?
    public var development: DevelopmentReview?
}

public struct ReceivingAlignmentPeriod {
    public let year: Int?
    public let title: String
    public let rows: [String]
}

public struct LeagueHonors: Equatable, Codable, Identifiable {
    public var id: Int { year }
    public let year, mvp, defender, rookie: Int
    public let mvpName, defenderName, rookieName: String
    /// Seasons from #433 on name offensive and defensive rookies separately. Older saves have one rookie award.
    public var defensiveRookie: Int?
    public var defensiveRookieName: String?

    public var recipients: [(award: String, player: Int, name: String)] {
        guard let defensiveRookie else {
            return [("Most valuable player", mvp, mvpName), ("Defender of the year", defender, defenderName),
                    ("Rookie of the year", rookie, rookieName)]
        }
        return [("Most valuable player", mvp, mvpName), ("Defender of the year", defender, defenderName),
                ("Offensive rookie of the year", rookie, rookieName),
                ("Defensive rookie of the year", defensiveRookie, defensiveRookieName ?? "Unawarded")]
    }
}

/// The seasons and honors shown on a recorded player's career file.
public struct RecordedPlayerHonors {
    public let seasons: [PlayerSeason]
    public let awards: [String]
    public let majorAwards, firstTeam, secondTeam, proBowls, championships: Int
}

public struct SalaryComparable: Equatable, Codable {
    public let median, count, cap: Int
    public var lowerQuartile, upperQuartile: Int?
}

public extension Career {
    /// Hall of Fame status, league awards and All-Pro or Pro Bowl selections, newest first.
    func awardHistory(for player: Int) -> [String] {
        awardHistory(for: player, checkingCancellation: {})
    }

    func awardHistory(for player: Int, checkingCancellation: () throws -> Void) rethrows -> [String] {
        try checkingCancellation()
        guard player >= 0 else { return [] }
        let selections = try positionHonors(for: player, checkingCancellation: checkingCancellation)
        return (hallOfFameLine(for: player).map { [$0] } ?? []) + leagueAwardHistory(for: player) + selections
    }

    func leagueAwardHistory(for player: Int) -> [String] {
        guard player >= 0 else { return [] }
        return (honors ?? []).reversed().flatMap { season in
            season.recipients.compactMap { win in
                win.player == player ? "\(season.year) · \(win.award)" : nil
            }
        }
    }

    func recordedPlayerHonors(for player: Int, checkingCancellation: () throws -> Void) rethrows -> RecordedPlayerHonors {
        try checkingCancellation()
        let seasons = priorSeasons(player)
        let champions = Dictionary(history.map { ($0.year, $0.champion) }, uniquingKeysWith: { _, last in last })
        var selections: [Int: [(team: HonorTeam, slot: HonorSlot)]] = [:]
        // Reuse the same rolls for the award lines and counts, including ballots reconstructed from older saves.
        let years = history.map(\.year).sorted(by: >)
        for year in years where selections[year] == nil {
            let roll = try honorRoll(year: year, checkingCancellation: checkingCancellation)
            selections[year] = roll?.selections(for: player) ?? []
        }
        try checkingCancellation()

        var counts: [HonorTeam: Int] = [:]
        var titles = 0
        for season in seasons {
            for pick in selections[season.year] ?? [] { counts[pick.team, default: 0] += 1 }
            if let champion = champions[season.year],
               season.splits.map({ $0[champion] != nil }) ?? (season.club == champion) {
                titles += 1
            }
        }
        let majorAwards = (honors ?? []).reduce(0) { count, season in
            count + (season.mvp == player ? 1 : 0) + (season.defender == player ? 1 : 0)
        }
        let awards: [String]
        if player >= 0 {
            let positionAwards = years.flatMap { year in
                (selections[year] ?? []).map { "\(year) · \($0.team.rawValue) · \($0.slot.rawValue)" }
            }
            awards = (hallOfFameLine(for: player).map { [$0] } ?? []) + leagueAwardHistory(for: player) + positionAwards
        } else {
            awards = []
        }
        return RecordedPlayerHonors(seasons: seasons, awards: awards, majorAwards: majorAwards,
                                    firstTeam: counts[.firstTeam, default: 0], secondTeam: counts[.secondTeam, default: 0],
                                    proBowls: counts[.proBowl, default: 0], championships: titles)
    }

    private func splitStatLines(_ splits: [Int: PlayerLine], at position: Position?) -> [String] {
        guard splits.count > 1 else { return [] }
        let clubsBySnaps = splits.sorted { a, b in
            a.value.snaps == b.value.snaps ? a.key < b.key : a.value.snaps > b.value.snaps
        }
        return clubsBySnaps.map { club, line in
            let name = clubs.indices.contains(club) ? clubs[club].name : "Club unrecorded"
            return name + " · " + line.headlineWithSnaps(at: position)
        }
    }

    func statClubSplits(for id: Int, year playedYear: Int, at position: Position) -> [String] {
        statClubSplits(for: id, year: playedYear, at: position, history: priorSeasons(id))
    }

    internal func statClubSplits(for id: Int, year playedYear: Int, at position: Position,
                                 history: @autoclosure () -> [PlayerSeason]) -> [String] {
        if playedYear == year, statistics[id] != nil, let teamStatistics {
            return splitStatLines(teamStatistics.compactMapValues { $0[id] }, at: position)
        }
        let season = history().last { $0.year == playedYear }
        return splitStatLines(season?.splits ?? [:], at: position)
    }

    func seasonStatLines(_ season: PlayerSeason, at position: Position?) -> [String] {
        let position = season.position ?? position
        let splits = splitStatLines(season.splits ?? [:], at: position)
        let club = clubs.indices.contains(season.club) ? clubs[season.club].name : "Club unrecorded"
        let label = splits.isEmpty ? club : "\(splits.count)-club total"
        var lines = ["\(season.year) · " + label, season.line.headlineWithSnaps(at: position)] + splits
        if position == .qb, let rush = season.line.historicalQBRushLine { lines.append(rush) }
        return lines
    }

    func receivingAlignmentFile(for id: Int) -> [ReceivingAlignmentPeriod] {
        let history = priorSeasons(id)
        let live = history.last?.year == year ? nil : statistics[id]
        guard live?.film?.receivingAlignment != nil || history.contains(where: { $0.line.film?.receivingAlignment != nil }) else { return [] }
        var combined = PlayerLine()
        var periods: [ReceivingAlignmentPeriod] = []
        var seasonsWithTargets = 0
        func rows(_ line: PlayerLine) -> [String] {
            let known = line.receivingAlignmentRows
            return known.isEmpty ? ["Alignment uncharted · \(line.catches)/\(line.targets) caught · \(line.receivingYards) yd"] : known
        }
        func append(_ period: Int, _ line: PlayerLine, club: Int?, splits: [Int: PlayerLine]?) {
            guard line.targets > 0 else { return }
            combined.add(line)
            seasonsWithTargets += 1
            let teams = splits?.filter { $0.value.targets > 0 } ?? [:]
            let onlyTeam = teams.count == 1 ? teams.first : nil
            let completeClub = onlyTeam.flatMap { team, part in
                part.targets == line.targets && part.catches == line.catches && part.receivingYards == line.receivingYards ? team : nil
            }
            let knownClub = completeClub ?? (splits == nil ? club : nil)
            let team = knownClub.flatMap { clubs.indices.contains($0) ? clubs[$0].name : nil }
            periods.append(ReceivingAlignmentPeriod(year: period, title: String(period) + (team.map { " · " + $0 } ?? ""), rows: rows(line)))
            if !teams.isEmpty && completeClub == nil {
                for id in teams.keys.sorted() {
                    guard clubs.indices.contains(id), let part = teams[id] else { continue }
                    periods.append(ReceivingAlignmentPeriod(year: period, title: "\(period) · \(clubs[id].name)", rows: rows(part)))
                }
            }
        }
        if let live { append(year, live, club: nil, splits: teamStatistics?.compactMapValues { $0[id] }) }
        for item in history.reversed() { append(item.year, item.line, club: item.club, splits: item.splits) }
        guard seasonsWithTargets > 1 else { return periods }
        return [ReceivingAlignmentPeriod(year: nil, title: "Career regular seasons", rows: rows(combined))] + periods
    }

    func receivingAlignmentRows(for id: Int, season: Int?) -> [String] {
        let file = receivingAlignmentFile(for: id)
        if let season { return file.first { $0.year == season }?.rows ?? [] }
        return file.first?.rows ?? []
    }

    func priorSeasons(_ playerID: Int) -> [PlayerSeason] { filedSeasons(for: playerID) ?? [] }

    func currentPersonnel() -> [Int: (player: Athlete, club: Int)] {
        currentPersonnelIndex { (player: $0, club: $1) }
    }

    internal func currentPersonnelIndex<Value>(_ value: (Athlete, Int) -> Value) -> [Int: Value] {
        var people: [Int: Value] = [:]
        forEachCurrentMember { player, club in people[player.id] = value(player, club) }
        return people
    }

    /// A subset of the current personnel index, using the same last-record precedence.
    func currentPersonnel(for ids: Set<Int>) -> [Int: (player: Athlete, club: Int)] {
        guard !ids.isEmpty else { return [:] }
        var people: [Int: (player: Athlete, club: Int)] = [:]
        forEachCurrentMember { player, club in
            if ids.contains(player.id) { people[player.id] = (player, club) }
        }
        return people
    }

    private func forEachCurrentMember(_ visit: (Athlete, Int) -> Void) {
        let reserves = market?.reserves
        for club in clubs {
            for player in club.players { visit(player, club.id) }
            for player in reserves?.injured[club.id] ?? [] { visit(player, club.id) }
            for player in reserves?.practice[club.id] ?? [] { visit(player, club.id) }
        }
        for waiver in reserves?.waivers ?? [] { visit(waiver.athlete, -1) }
        for player in market?.freeAgents ?? [] { visit(player, -1) }
    }

    /// A single lookup uses the same last-record precedence as the full personnel index.
    func currentPersonnel(for id: Int) -> (player: Athlete, club: Int)? {
        if let agent = market?.freeAgents.last(where: { $0.id == id }) {
            return (agent, -1)
        }
        let reserves = market?.reserves
        if let waiver = reserves?.waivers.last(where: { $0.id == id }) {
            return (waiver.athlete, -1)
        }
        for club in clubs.reversed() {
            if let player = reserves?.practice[club.id]?.last(where: { $0.id == id })
                ?? reserves?.injured[club.id]?.last(where: { $0.id == id })
                ?? club.players.last(where: { $0.id == id }) {
                return (player, club.id)
            }
        }
        return nil
    }

    mutating func archiveStatistics() {
        guard honors?.contains(where: { $0.year == year }) != true else { return }
        var archive = historyArchive.active ?? [:]
        var offense: (Athlete, Double)?
        var defense: (Athlete, Double)?
        var rookie: (Athlete, Double)?
        var rookies = Set<Int>()
        let names = currentPersonnel()
        for id in statistics.keys.sorted() {
            guard let line = statistics[id], let (p, club) = names[id] else { continue }
            var splits: [Int: PlayerLine] = [:]
            for (team, records) in teamStatistics ?? [:] {
                if let output = records[id] { splits[team] = output }
            }
            let creditedClub = splits.keys.sorted().max { splits[$0]!.snaps < splits[$1]!.snaps } ?? club
            let observer = userClub ?? max(0, creditedClub)
            archive[id, default: []].append(PlayerSeason(year: year, club: creditedClub, line: line, name: p.name, position: p.position,
                grade: Evaluation.grade(p, observer: observer, evidence: line.positionSnaps(at: p.position)),
                abilityOnFilm: line.positionSnaps(at: p.position) > 0 ? p.grade : nil, splits: splits.count > 1 ? splits : nil))
            let passing = Double(line.passYards) / 64 + Double(line.passTD * 3 - line.interceptions * 2)
            let skill = Double(line.rushYards + line.receivingYards) / 15 + Double(line.rushTD + line.receivingTD) * 4
            let defensive = line.defensiveSacks * 4 + Double(line.takeaways * 7) + Double(line.pressures) * 0.38
            let value = max(skill, passing)
            if value > (offense?.1 ?? -.infinity) { offense = (p,value) }
            if defensive > (defense?.1 ?? -.infinity) { defense = (p,defensive) }
            let college = draftArchive?[id]
            let classYear = college?.collegeClassYear ?? college?.selectionProjection?.year
            let firstSeason = classYear.map { $0 == year } ?? (college?.draftSlot != nil && archive[id]?.count == 1)
            if firstSeason || (year == history.first?.year && p.age <= 22) {
                rookies.insert(id)
                if max(value, defensive) > (rookie?.1 ?? -.infinity) { rookie = (p,max(value,defensive)) }
            }
        }
        historyArchive.active = archive
        // The awards read the same production ballot as the All-Pro teams (#433). The older totals remain only for a
        // season with no qualified ballot.
        let ballot = AwardBallot(lines: honorBallot(year: year), standings: Standings.table(schedule), rookies: rookies)
        let mvp = ballot.mostValuable.map { ($0.player, $0.name) } ?? offense.map { ($0.0.id, $0.0.name) }
        let defender = ballot.defender.map { ($0.player, $0.name) } ?? defense.map { ($0.0.id, $0.0.name) }
        let ballotRookies = ballot.offensiveRookie != nil || ballot.defensiveRookie != nil
        let firstYear = ballotRookies ? ballot.offensiveRookie.map { ($0.player, $0.name) } : rookie.map { ($0.0.id, $0.0.name) }
        if let mvp, let defender {
            var previous = honors ?? []
            var award = LeagueHonors(year: year, mvp: mvp.0, defender: defender.0, rookie: firstYear?.0 ?? -1,
                                     mvpName: mvp.1, defenderName: defender.1, rookieName: firstYear?.1 ?? "Unawarded")
            if ballotRookies {
                award.defensiveRookie = ballot.defensiveRookie?.player ?? -1
                award.defensiveRookieName = ballot.defensiveRookie?.name ?? "Unawarded"
            }
            previous.append(award)
            honors = previous
        }
    }

    mutating func updateComparables() {
        guard var ledger = market else { return }
        var samples: [String: [Int]] = [:]
        for club in clubs {
            for player in club.players {
                guard let deal = ledger.contracts[player.id], deal.years > 0, let annual = deal.regularMarketAnnual else { continue }
                // Group deals by the independent public read agents price with. No club knows the hidden overall.
                let read = overallRead(of: player, by: nil)
                let band = "\(player.position.rawValue)-\(read / 8)"
                samples[band, default: []].append(annual)
            }
        }
        ledger.comparables = samples.mapValues { values in
            let ordered = values.sorted()
            return SalaryComparable(median: ordered[ordered.count / 2], count: ordered.count, cap: ledger.cap,
                                    lowerQuartile: ordered[(ordered.count - 1) / 4], upperQuartile: ordered[(ordered.count - 1) * 3 / 4])
        }
        market = ledger
    }
}
