import Foundation

// The figures behind the matchup brief, another club's report, the schedule and the advance sheet (#495).
// Everything a screen shows about a club comes from here, so the screens hold no football arithmetic.
// Other clubs' players are ordered and described by the observing club's read, never by true ratings (#237).

/// One club's regular season in team totals, from the games it has played.
public struct ClubSeasonFigures: Equatable {
    public let club: Int
    public var games = 0, pointsFor = 0, pointsAgainst = 0
    public var passYards = 0, rushYards = 0, sacksTaken = 0, takeaways = 0
    /// Pass attempts plus sacks taken, and rushing attempts.
    public var dropbacks = 0, rushes = 0
    public var sacks = 0.0

    /// The share of the club's scrimmage plays that were called passes. Nil before its first game.
    public var passShare: Double? {
        dropbacks + rushes == 0 ? nil : Double(dropbacks) / Double(dropbacks + rushes)
    }
}

/// A team figure both clubs are compared on, per game.
public enum TeamFigure: String, CaseIterable, Identifiable {
    case points = "Points", pointsAllowed = "Points allowed", passYards = "Pass yards", rushYards = "Rush yards"
    case sacks = "Sacks", sacksAllowed = "Sacks allowed", takeaways = "Takeaways"

    public var id: Self { self }
    public var lowerIsBetter: Bool { self == .pointsAllowed || self == .sacksAllowed }

    public func perGame(_ club: ClubSeasonFigures) -> Double {
        guard club.games > 0 else { return 0 }
        let total: Double
        switch self {
        case .points: total = Double(club.pointsFor)
        case .pointsAllowed: total = Double(club.pointsAgainst)
        case .passYards: total = Double(club.passYards)
        case .rushYards: total = Double(club.rushYards)
        case .sacks: total = club.sacks
        case .sacksAllowed: total = Double(club.sacksTaken)
        case .takeaways: total = Double(club.takeaways)
        }
        return total / Double(club.games)
    }
}

/// One team figure for the GM's club and another club, each with its place among the clubs that have played.
public struct TeamFigureRow: Identifiable, Equatable {
    public let figure: TeamFigure
    public let ours, theirs: Double
    public let ourRank, theirRank: Int
    public var id: TeamFigure { figure }
    /// True when the GM's club has the better figure, false when the other club does, nil when level.
    public var oursBetter: Bool? {
        ours == theirs ? nil : ((ours > theirs) != figure.lowerIsBetter)
    }
}

/// How a club's coaches play: its systems and how often it passes, protects and sends pressure.
public struct ClubTendencies: Equatable {
    public let attack: Attack
    public let coverage: Coverage
    /// The share of plays that were passes this season. Nil before the club's first game.
    public let passShare: Double?
    public let extraProtection, pressureCalls, nickel: Double
}

/// A matchup the staff expects to matter: one of the GM's players against one of the opponent's.
public struct MatchupDuel: Identifiable, Equatable {
    public let ours, theirs: Athlete
    public var id: String { "\(ours.id)-\(theirs.id)" }
}

/// A player who cannot play this week, and who takes his place.
public struct UnavailablePlayer: Identifiable, Equatable {
    public let player: Athlete
    /// The first healthy player below him on his position's chart. For a player off the chart (injured
    /// reserve), the first healthy player at the position. Nil when the club has none.
    public let next: Athlete?
    public let onInjuredReserve: Bool
    /// His place on his position's chart, 1 for the first man. Nil when he is off the chart.
    public var chartSlot: Int? = nil
    public var id: Int { player.id }
}

/// A starter on a club's depth chart with the seasons left on his contract.
public struct LineupRow: Identifiable, Equatable {
    public let player: Athlete
    /// Seasons left on his contract, this one included. Nil when the contract is not on file.
    public let yearsLeft: Int?
    public var id: Int { player.id }
}

public enum LineupUnit: String, CaseIterable, Identifiable {
    case offense = "Offense", defense = "Defense", specialTeams = "Special teams"
    public var id: Self { self }
    public var positions: [Position] {
        switch self {
        case .offense: return [.qb, .rb, .wr, .te, .ot, .og, .c]
        case .defense: return [.edge, .dt, .lb, .cb, .s]
        case .specialTeams: return [.k, .p]
        }
    }
}

/// A club's draft picks for one year: the ones it holds and the ones of its own it has traded away.
public struct ClubPickYear: Identifiable, Equatable {
    public let year: Int
    public let held, tradedAway: [PickRight]
    public var id: Int { year }
}

/// One filed move by a club.
public struct ClubMove: Identifiable, Equatable {
    public enum Kind: String {
        case trade = "Trade", signing = "Signing", release = "Release", waiver = "Waiver", staff = "Staff"
        case draft = "Draft", injury = "Injury", move = "Move"
    }
    public let id: Int
    public let year, week: Int
    public let phase: LeaguePhase
    public let summary: String
    public let kind: Kind
    /// "Week 5" in season, otherwise the offseason step.
    public var period: String { phase == .season ? Career.weekName(week) : phase.rawValue }

    static func kind(of summary: String) -> Kind {
        let text = summary.lowercased()
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        if has("traded ", "trade ") { return .trade }
        if has("claimed ") { return .waiver }
        if has("released ", "waived ") { return .release }
        if has("hired ", "appointed ", "dismissed ", "fired ") { return .staff }
        if has("selected ", "chose ") { return .draft }
        if has("injured reserve", "activated ") { return .injury }
        if has("signed ", "extension with", "franchise tag", "joined ", "re-signed ") { return .signing }
        return .move
    }
}

/// A club's regular season against groups of opponents, and what is left.
public struct ScheduleSplits: Equatable {
    public struct Record: Equatable {
        public var wins = 0, losses = 0, ties = 0
        public var label: String { ties == 0 ? "\(wins)–\(losses)" : "\(wins)–\(losses)–\(ties)" }
    }
    public var overall = Record(), home = Record(), away = Record(), division = Record()
    /// The combined winning share of the opponents still to play, counting a tie as half. Nil when none have played.
    public var remainingOpponentShare: Double?
    public var gamesLeft = 0
}

/// What a multiweek advance to a week will do before any optional stop.
public struct AdvancePreview: Equatable {
    public let destination: Int
    /// The GM's club's games that are played on the way.
    public let games: Int
    /// The weeks the calendar always stops at before the destination, in order.
    public let stops: [Stop]

    public enum Stop: Equatable {
        case tradeDeadline(week: Int), playoffField(week: Int)
        public var week: Int {
            switch self {
            case .tradeDeadline(let week), .playoffField(let week): return week
            }
        }
    }
    /// The week the calendar actually reaches if nothing optional stops it.
    public var arrival: Int { stops.first?.week ?? destination }
}

public extension Career {
    // MARK: Team figures

    /// Every club's regular-season team totals, indexed by club.
    func clubSeasonFigures() -> [ClubSeasonFigures] {
        var figures = clubs.indices.map { ClubSeasonFigures(club: $0) }
        for game in schedule where game.week <= 18 {
            guard let home = game.homeScore, let away = game.awayScore,
                  figures.indices.contains(game.home), figures.indices.contains(game.away) else { continue }
            figures[game.home].games += 1
            figures[game.away].games += 1
            figures[game.home].pointsFor += home
            figures[game.home].pointsAgainst += away
            figures[game.away].pointsFor += away
            figures[game.away].pointsAgainst += home
        }
        for (club, lines) in teamStatistics ?? [:] where figures.indices.contains(club) {
            for line in lines.values {
                figures[club].passYards += line.passYards
                figures[club].rushYards += line.rushYards
                figures[club].sacksTaken += line.sacksTaken
                figures[club].takeaways += line.takeaways
                figures[club].dropbacks += line.attempts + line.sacksTaken
                figures[club].rushes += line.rushes
                figures[club].sacks += line.defensiveSacks
            }
        }
        return figures
    }

    /// A club's place in the league on one figure, 1 for the best. Clubs level on the figure share a place.
    /// Nil until the club has played.
    static func rank(of club: Int, on figure: TeamFigure, in figures: [ClubSeasonFigures]) -> Int? {
        guard figures.indices.contains(club), figures[club].games > 0 else { return nil }
        let own = figure.perGame(figures[club])
        let better = figures.filter { $0.games > 0 && $0.club != club }.filter {
            let other = figure.perGame($0)
            return figure.lowerIsBetter ? other < own : other > own
        }
        return better.count + 1
    }

    /// The two clubs side by side on every team figure. Empty until both have played a game.
    func teamComparison(_ club: Int, against opponent: Int) -> [TeamFigureRow] {
        let figures = clubSeasonFigures()
        // Yardage and sack figures need the team lines; an older save without them compares points only.
        let charted = teamStatistics != nil
        return TeamFigure.allCases.compactMap { figure in
            guard charted || figure == .points || figure == .pointsAllowed,
                  let ours = Self.rank(of: club, on: figure, in: figures),
                  let theirs = Self.rank(of: opponent, on: figure, in: figures) else { return nil }
            return TeamFigureRow(figure: figure, ours: figure.perGame(figures[club]), theirs: figure.perGame(figures[opponent]),
                                 ourRank: ours, theirRank: theirs)
        }
    }

    // MARK: Tendencies

    /// How a staff plan plays, with the club's actual pass share when it has played.
    func tendencies(of plan: StaffPlan, season: ClubSeasonFigures?) -> ClubTendencies {
        ClubTendencies(attack: plan.offense, coverage: plan.defense, passShare: season?.passShare,
                       extraProtection: plan.baseProtectionShare, pressureCalls: plan.baseBlitzRate, nickel: plan.baseNickelRate)
    }

    func tendencies(of club: Int) -> ClubTendencies {
        tendencies(of: clubs[club].plan, season: clubSeasonFigures()[club])
    }

    /// The league's ordinary tendencies: the mean of every club's. The systems are the most common ones.
    func leagueTendencies() -> ClubTendencies {
        let figures = clubSeasonFigures()
        let all = clubs.indices.map { tendencies(of: clubs[$0].plan, season: figures[$0]) }
        func mean(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }
        let shares = all.compactMap(\.passShare)
        func common<T: Hashable & RawRepresentable>(_ values: [T]) -> T where T.RawValue == String {
            Dictionary(grouping: values, by: { $0 }).max { ($0.value.count, $1.key.rawValue) < ($1.value.count, $0.key.rawValue) }!.key
        }
        return ClubTendencies(attack: common(all.map(\.attack)), coverage: common(all.map(\.coverage)),
                              passShare: shares.isEmpty ? nil : mean(shares),
                              extraProtection: mean(all.map(\.extraProtection)), pressureCalls: mean(all.map(\.pressureCalls)),
                              nickel: mean(all.map(\.nickel)))
    }

    // MARK: Players

    /// The middle of the observing club's read of a player: exact for its own players.
    private func readMiddle(_ player: Athlete, observer: Int) -> Double {
        let report = proScoutingReport(for: player, observer: observer)
        return Double(report.low + report.high) / 2
    }

    /// The first healthy player on a club's chart at a position.
    func firstAvailable(_ club: Int, at position: Position, skipping: Set<Int> = []) -> Athlete? {
        clubs[club].depth(at: position).first { $0.weeksOut == 0 && !skipping.contains($0.id) }
    }

    /// The individual matchups for the week, the GM's player first: his tackle against their edge rusher,
    /// his receiver against their corner, his corner against their receiver, his edge rusher against their
    /// tackle, and the two quarterbacks.
    func keyDuels(for club: Int, against opponent: Int) -> [MatchupDuel] {
        let pairs: [(Position, Position)] = [(.ot, .edge), (.wr, .cb), (.cb, .wr), (.edge, .ot), (.qb, .qb)]
        return pairs.compactMap { ours, theirs in
            guard let mine = firstAvailable(club, at: ours), let his = firstAvailable(opponent, at: theirs) else { return nil }
            return MatchupDuel(ours: mine, theirs: his)
        }
    }

    /// The players on a club the observing club rates highest, best first. Its own players rank by true rating.
    func bestPlayers(of club: Int, observer: Int, limit: Int = 5) -> [Athlete] {
        let rated = clubs[club].players.map { ($0, readMiddle($0, observer: observer)) }
        return rated.sorted { ($0.1, -$0.0.id) > ($1.1, -$1.0.id) }.prefix(limit).map(\.0)
    }

    /// A club's players who are out, longest absence first, each with the healthy player who moves up for
    /// him: the first healthy man below him on the chart, never the starter ahead of an injured backup.
    func unavailablePlayers(of club: Int) -> [UnavailablePlayer] {
        let active = clubs[club].players.filter { $0.weeksOut > 0 }.map { ($0, false) }
        let reserve = (market?.reserves?.injured[club] ?? []).map { ($0, true) }
        return (active + reserve).sorted { ($0.0.weeksOut, -$0.0.id) > ($1.0.weeksOut, -$1.0.id) }.map { player, reserved in
            let chart = clubs[club].depth(at: player.position)
            guard !reserved, let slot = chart.firstIndex(where: { $0.id == player.id }) else {
                return UnavailablePlayer(player: player, next: firstAvailable(club, at: player.position, skipping: [player.id]),
                                         onInjuredReserve: reserved)
            }
            return UnavailablePlayer(player: player, next: chart.dropFirst(slot + 1).first { $0.weeksOut == 0 },
                                     onInjuredReserve: reserved, chartSlot: slot + 1)
        }
    }

    /// The starters on a club's depth chart for one unit, in chart order, with their contract years.
    func lineup(of club: Int, unit: LineupUnit) -> [LineupRow] {
        let team = clubs[club]
        return unit.positions.flatMap { position in
            team.depth(at: position).prefix(position.startingJobs(in: team.plan)).map { player in
                LineupRow(player: player, yearsLeft: market?.extensions[player.id] == nil ? market?.contracts[player.id]?.years
                          : (market?.contracts[player.id]?.years ?? 0) + (market?.extensions[player.id]?.years ?? 0))
            }
        }
    }

    /// A club's starters in the last year of their contracts with no extension signed.
    func startersNearingFreeAgency(of club: Int) -> [Athlete] {
        LineupUnit.allCases.flatMap { lineup(of: club, unit: $0) }.filter { ($0.yearsLeft ?? 2) <= 1 }.map(\.player)
    }

    // MARK: Picks and moves

    /// A club's draft picks by year: those it holds, and its own that another club now holds.
    func pickYears(of club: Int) -> [ClubPickYear] {
        let held = availablePicks(club)
        let spent = Set((draft?.order.prefix(draft?.cursor ?? 0) ?? []).map(\.id))
        let away = (pickRights ?? []).filter { $0.original == club && $0.owner != club && $0.compensatory == nil && !spent.contains($0.id) }
        func ordered(_ picks: [PickRight]) -> [PickRight] {
            picks.sorted { ($0.round, $0.compensatory ?? 0, $0.original) < ($1.round, $1.compensatory ?? 0, $1.original) }
        }
        return Set(held.map(\.year) + away.map(\.year)).sorted().map { year in
            ClubPickYear(year: year, held: ordered(held.filter { $0.year == year }), tradedAway: ordered(away.filter { $0.year == year }))
        }
    }

    /// A club's most recent filed moves, newest first.
    func clubMoves(_ club: Int, limit: Int = 12) -> [ClubMove] {
        clubMoves(club, limit: limit, checkingCancellation: {})
    }

    /// Stops a superseded read between filed transaction years.
    func clubMoves(_ club: Int, limit: Int = 12, checkingCancellation: () throws -> Void) rethrows -> [ClubMove] {
        guard let market, limit > 0 else { return [] }
        let name = clubs[club].name
        var moves: [ClubMove] = []
        for year in market.transactionYears.sorted(by: >) {
            try checkingCancellation()
            for (index, entry) in (market.transactions(in: year) ?? []).enumerated().reversed() {
                let kind = ClubMove.kind(of: entry.summary)
                // Older transactions held only text. Keep the ones that name the club and a recognised move.
                guard entry.clubIDs?.contains(club) ?? (entry.summary.contains(name) && kind != .move) else { continue }
                moves.append(ClubMove(id: year * 100_000 + index, year: year, week: entry.week, phase: entry.phase,
                                      summary: entry.summary, kind: kind))
                if moves.count >= limit { return moves }
            }
        }
        return moves
    }

    // MARK: Schedule

    /// A club's regular-season fixtures in week order.
    func regularSeason(of club: Int) -> [Fixture] {
        schedule.filter { $0.week <= 18 && $0.includes(club) }.sorted { ($0.week, $0.id) < ($1.week, $1.id) }
    }

    /// The week a club has no regular-season game. Nil when it plays every week on file.
    func byeWeek(of club: Int) -> Int? {
        let weeks = Set(regularSeason(of: club).map(\.week))
        guard !weeks.isEmpty else { return nil }
        return (1...18).first { !weeks.contains($0) }
    }

    func scheduleSplits(of club: Int) -> ScheduleSplits {
        var splits = ScheduleSplits()
        let table = Standings.table(schedule)
        var wins = 0.0, played = 0
        for game in regularSeason(of: club) {
            let rival = game.home == club ? game.away : game.home
            guard game.played else {
                splits.gamesLeft += 1
                if table.indices.contains(rival) {
                    let row = table[rival]
                    wins += Double(row.wins) + Double(row.ties) / 2
                    played += row.wins + row.losses + row.ties
                }
                continue
            }
            func count(_ record: inout ScheduleSplits.Record) {
                if game.winner == club { record.wins += 1 } else if game.winner == nil { record.ties += 1 } else { record.losses += 1 }
            }
            count(&splits.overall)
            if game.home == club { count(&splits.home) } else { count(&splits.away) }
            if rival / 4 == club / 4 { count(&splits.division) }
        }
        splits.remainingOpponentShare = played == 0 ? nil : wins / Double(played)
        return splits
    }

    // MARK: Advance

    /// What `advance(to:)` does on the way to a week: the GM's games played and the stops it always makes.
    func advancePreview(to destinationWeek: Int) -> AdvancePreview {
        let end = min(23, max(week + 1, destinationWeek))
        var stops: [AdvancePreview.Stop] = []
        if market?.phase == .season, week < Self.tradeDeadlineWeek, end > Self.tradeDeadlineWeek {
            stops.append(.tradeDeadline(week: Self.tradeDeadlineWeek))
        }
        if week < 19, end > 19 { stops.append(.playoffField(week: 19)) }
        let games = userClub.map { club in schedule.filter { $0.includes(club) && !$0.played && $0.week >= week && $0.week < end }.count } ?? 0
        return AdvancePreview(destination: end, games: games, stops: stops)
    }
}
