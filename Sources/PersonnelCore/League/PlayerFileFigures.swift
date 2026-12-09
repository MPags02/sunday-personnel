import Foundation

// Figures for the iPhone player file (#486): what drives a player's development as rows, one season game by
// game, and where a season total ranks in the league. Each one reads what the file already shows elsewhere.

/// One thing that moves a player's development outlook, as a row: what it is, the fact, and which way it pushes.
public struct DevelopmentDriver: Equatable, Identifiable {
    public enum Effect: String {
        case helps = "Helps", steady = "Steady", hurts = "Hurts", none = "None"
    }

    public let label, fact: String
    public let effect: Effect
    public var id: String { label }
}

/// The observing club's potential estimate and the figures that explain its development outlook.
public struct PlayerDevelopmentRead {
    public let potential: PotentialRead
    public let outlook: DevelopmentOutlook
    public let drivers: [DevelopmentDriver]
}

/// One game on a player's season chart: the week, the opponent and result, the bar's value and the game's line.
public struct PlayerGameFigure: Equatable, Identifiable {
    public let week, opponent: Int
    public let home: Bool
    public let points, opponentPoints: Int
    public let value: Double
    /// The game's figures, in the order of the chart's labels.
    public let cells: [String]
    public var id: Int { week }

    /// "W 27-20", "L 13-16" or "T 20-20".
    public var result: String {
        let mark = points > opponentPoints ? "W" : points < opponentPoints ? "L" : "T"
        return "\(mark) \(points)-\(opponentPoints)"
    }
}

/// A player's regular season game by game, on the statistic that says most about his position.
public struct PlayerGameChart: Equatable {
    public let year: Int
    /// What the bars measure, such as "Receiving yards".
    public let measure: String
    public let labels: [String]
    /// Oldest game first. A week with no game on file is absent.
    public let games: [PlayerGameFigure]
}

public extension Career {
    /// Read the situation once so the player file can show the estimate and its drivers together.
    func playerDevelopmentRead(of player: Athlete, observer: Int) -> PlayerDevelopmentRead? {
        guard clubs.indices.contains(observer), let situation = developmentSituation(of: player, observer: observer) else { return nil }
        return PlayerDevelopmentRead(potential: situation.potential, outlook: situation.outlook,
                                     drivers: developmentDrivers(for: situation))
    }

    /// The outlook's inputs as rows, in the order the reason line gives them. Every one is something the observing
    /// club can see. Retired players have none.
    func developmentDrivers(of player: Athlete, observer: Int) -> [DevelopmentDriver] {
        guard clubs.indices.contains(observer), let situation = developmentSituation(of: player, observer: observer) else { return [] }
        return developmentDrivers(for: situation)
    }

    private func developmentDrivers(for situation: DevelopmentSituation) -> [DevelopmentDriver] {
        var rows: [DevelopmentDriver] = []
        let work: (String, DevelopmentDriver.Effect)
        switch situation.role {
        case .starter: work = ("Starting snaps", .helps)
        case .rotation: work = ("Rotation snaps", .steady)
        case .reserve: work = ("Few snaps", .hurts)
        case .practiceSquad: work = ("Practice squad", .hurts)
        case .injuredReserve: work = ("Injured reserve", .hurts)
        case .unsigned: work = ("Unsigned", .hurts)
        }
        rows.append(DevelopmentDriver(label: "Playing time", fact: work.0, effect: work.1))
        if situation.role != .unsigned {
            rows.append(DevelopmentDriver(label: "Development coach",
                                          fact: situation.strongCoach ? "Strong" : situation.weakCoach ? "Weak" : "Average",
                                          effect: situation.strongCoach ? .helps : situation.weakCoach ? .hurts : .steady))
        }
        let next = situation.age + 1, decline = PlayerCeiling.declineAge(situation.position)
        let aging = Aging.expectedLoss(age: next, position: situation.position) > 0
        let learned = next >= decline || situation.potential.peaked
        rows.append(DevelopmentDriver(label: "Age", fact: aging ? "\(situation.age), starting to cost him"
                                        : learned ? "\(situation.age), at his peak" : "\(situation.age), still learning",
                                      effect: aging ? .hurts : learned ? .steady : .helps))
        if situation.age < decline - 1, situation.role != .unsigned {
            rows.append(DevelopmentDriver(label: "Mentor", fact: situation.mentor?.name ?? "None in the room",
                                          effect: situation.mentor == nil ? DevelopmentDriver.Effect.none : .helps))
        }
        return rows
    }

    /// One regular season of a player's games for the file's bar chart. Nil for a position with no counting
    /// statistic (the offensive line) and for a season with no game of his on file.
    func gameChart(for player: Athlete, season: Int) -> PlayerGameChart? {
        gameChart(for: player, season: season, checkingCancellation: {})
    }

    func gameChart(for player: Athlete, season: Int, checkingCancellation: () throws -> Void) rethrows -> PlayerGameChart? {
        let measure: String, labels: [String]
        switch player.position {
        case .qb: (measure, labels) = ("Passing yards", ["Cmp", "Att", "Yds", "TD"])
        case .rb: (measure, labels) = ("Rushing yards", ["Car", "Yds", "TD", "Rec"])
        case .wr, .te: (measure, labels) = ("Receiving yards", ["Tgt", "Rec", "Yds", "TD"])
        case .dt, .edge, .lb, .cb, .s: (measure, labels) = ("Tackles", ["Tkl", "Sck", "TFL", "PD"])
        case .k: (measure, labels) = ("Field goals", ["FGM", "FGA"])
        case .p: (measure, labels) = ("Punts", ["Punts", "In 20"])
        case .ot, .og, .c: return nil
        }
        var games: [Int: PlayerGameFigure] = [:]
        try forEachGameLogPage(in: [season], checkingCancellation: checkingCancellation) { records in
            for record in records where games[record.week] == nil {
                let home = record.homePlayerIDs.contains(player.id)
                guard home || record.awayPlayerIDs.contains(player.id), let counts = record.readCounts() else { continue }
                try checkingCancellation()
                func count(_ key: String) -> Int { counts[key]?[player.id] ?? 0 }
                func count(_ stat: LeaderStat) -> Int { count(stat.rawValue) }
                let value: Double, cells: [String]
                switch player.position {
                case .qb:
                    value = Double(count(.passing))
                    cells = [count("completions"), count("passAttempts"), count(.passing), count("passTD")].map(String.init)
                case .rb:
                    value = Double(count(.rushing))
                    cells = [count("carries"), count(.rushing), count("rushTD"), count("catches")].map(String.init)
                case .wr, .te:
                    value = Double(count(.receiving))
                    cells = [count("targets"), count("catches"), count(.receiving), count("receivingTD")].map(String.init)
                case .k:
                    value = Double(count(.fieldGoals))
                    cells = [count(.fieldGoals), count("fgAttempts")].map(String.init)
                case .p:
                    value = Double(count("punts"))
                    cells = [count("punts"), count(.puntsInside20)].map(String.init)
                default:
                    let tackles = count("soloStops") + count("primaryStopsWithHelp") + count("tackleAssists")
                    let sacks = counts["halfSackUnits"]?[player.id].map { Double($0) / 2 } ?? Double(count(.sacks))
                    value = Double(tackles)
                    cells = [String(tackles), sacks == sacks.rounded() ? String(Int(sacks)) : String(format: "%.1f", sacks),
                             String(count(.tacklesForLoss)), String(count(.passesDefended))]
                }
                games[record.week] = PlayerGameFigure(week: record.week, opponent: home ? record.away : record.home, home: home,
                                                      points: home ? record.homePoints : record.awayPoints,
                                                      opponentPoints: home ? record.awayPoints : record.homePoints,
                                                      value: value, cells: cells)
            }
        }
        guard !games.isEmpty else { return nil }
        return PlayerGameChart(year: season, measure: measure, labels: labels, games: games.values.sorted { $0.week < $1.week })
    }

    /// Where a player's season total ranks in the league, 1 for the leader. Nil for a rate, for a figure where
    /// fewer is better, for a zero, and for a season whose league lines are no longer on hand (only this season
    /// and the last one are).
    func seasonStatRank(of player: Int, in column: StatColumn, year season: Int) -> Int? {
        guard !column.isRate, !column.lowerIsBetter else { return nil }
        let lines: [Int: PlayerLine]
        if season == year, statistics[player] != nil {
            lines = statistics
        } else if season == (market?.phase.preparesNextSeason == true ? year : year - 1), let last = market?.lastSeason {
            lines = last
        } else { return nil }
        guard let line = lines[player], let own = column.value(line), own > 0 else { return nil }
        return 1 + lines.values.reduce(0) { $0 + ((column.value($1) ?? 0) > own ? 1 : 0) }
    }
}
