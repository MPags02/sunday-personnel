import Foundation

/// A family of statistics shown together in a season stat table (#452).
public enum StatGroup: String, CaseIterable, Identifiable {
    case passing, rushing, receiving, defense, kicking, punting, returns

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .passing: return "Passing"
        case .rushing: return "Rushing"
        case .receiving: return "Receiving"
        case .defense: return "Defense"
        case .kicking: return "Kicking"
        case .punting: return "Punting"
        case .returns: return "Returns"
        }
    }

    /// Every column the group files, in reading order. A player's full line shows all of them.
    public var columns: [StatColumn] {
        switch self {
        case .passing:
            return [.completions, .attempts, .completionPercentage, .passYards, .yardsPerAttempt, .passTouchdowns,
                    .interceptions, .sacksTaken, .sackYards, .passerRating]
        case .rushing: return [.rushes, .rushYards, .yardsPerCarry, .rushTouchdowns, .fumbles, .fumblesLost]
        case .receiving: return [.targets, .receptions, .receivingYards, .yardsPerReception, .receivingTouchdowns, .catchRate]
        case .defense:
            return [.tackles, .soloTackles, .tacklesForLoss, .sacks, .pressures, .defensiveInterceptions,
                    .passesDefended, .forcedFumbles]
        case .kicking:
            return [.fieldGoals, .fieldGoalAttempts, .fieldGoalPercentage, .longestFieldGoal, .extraPoints, .extraPointAttempts]
        case .punting: return [.punts, .puntYards, .puntAverage, .netPuntAverage, .puntsInsideTwenty]
        case .returns:
            return [.kickReturns, .kickReturnYards, .kickReturnAverage, .puntReturns, .puntReturnYards,
                    .puntReturnAverage, .returnTouchdowns]
        }
    }

    /// The columns that fit across an iPhone table, most telling first.
    public var tableColumns: [StatColumn] {
        switch self {
        case .passing: return [.passYards, .completionPercentage, .passTouchdowns, .interceptions, .passerRating]
        case .rushing: return [.rushes, .rushYards, .yardsPerCarry, .rushTouchdowns]
        case .receiving: return [.receptions, .receivingYards, .yardsPerReception, .receivingTouchdowns]
        case .defense: return [.tackles, .tacklesForLoss, .sacks, .defensiveInterceptions, .passesDefended]
        case .kicking: return [.fieldGoals, .fieldGoalAttempts, .fieldGoalPercentage, .longestFieldGoal]
        case .punting: return [.punts, .puntAverage, .netPuntAverage, .puntsInsideTwenty]
        case .returns: return [.kickReturnYards, .kickReturnAverage, .puntReturnYards, .returnTouchdowns]
        }
    }

    /// The column a table sorts by until the player picks another.
    public var defaultSort: StatColumn {
        switch self {
        case .passing: return .passYards
        case .rushing: return .rushYards
        case .receiving: return .receivingYards
        case .defense: return .tackles
        case .kicking: return .fieldGoals
        case .punting: return .puntYards
        case .returns: return .kickReturnYards
        }
    }

    /// Whether a season line belongs in this group's table.
    public func includes(_ line: PlayerLine) -> Bool {
        switch self {
        case .passing: return line.attempts > 0
        case .rushing: return line.rushes > 0
        case .receiving: return line.targets > 0 || line.catches > 0
        case .defense:
            return line.tackleCount > 0 || line.defensiveSacks > 0 || line.pressures > 0
                || (line.interceptionsMade ?? 0) > 0 || (line.passBreakups ?? 0) > 0 || (line.lossTackles?.total ?? 0) > 0
        case .kicking: return line.fieldGoalAttempts > 0 || (line.kickScoring?.extraPointAttempts ?? 0) > 0
        case .punting: return (line.punting?.punts ?? 0) > 0
        case .returns: return line.kickReturnLine.attempts + line.puntReturnLine.attempts > 0
        }
    }

    /// Volume a player needs per club game before a rate column ranks him among the qualified players, as the NFL's
    /// own rate leaderboards require. Nil when the group's rates need no minimum.
    var qualifyingVolumePerGame: (column: StatColumn, perGame: Double)? {
        switch self {
        case .passing: return (.attempts, 14)
        case .rushing: return (.rushes, 6.25)
        case .receiving: return (.receptions, 1.875)
        case .kicking: return (.fieldGoalAttempts, 1)
        case .punting: return (.punts, 2.5)
        case .returns: return nil
        case .defense: return nil
        }
    }

    /// The groups a player's own stat page leads with: his position's group first, then any other group he filed.
    public static func groups(for position: Position?, lines: [PlayerLine]) -> [StatGroup] {
        let lead: [StatGroup]
        switch position {
        case .qb: lead = [.passing, .rushing]
        case .rb: lead = [.rushing, .receiving]
        case .wr, .te: lead = [.receiving, .rushing]
        case .k: lead = [.kicking]
        case .p: lead = [.punting]
        case .dt, .edge, .lb, .cb, .s: lead = [.defense]
        default: lead = []
        }
        let filed = allCases.filter { group in lines.contains { group.includes($0) } }
        return lead.filter(filed.contains) + filed.filter { !lead.contains($0) }
    }
}

/// One statistic in a season stat table.
public enum StatColumn: String, CaseIterable, Identifiable {
    case completions, attempts, completionPercentage, passYards, yardsPerAttempt, passTouchdowns, interceptions
    case sacksTaken, sackYards, passerRating
    case rushes, rushYards, yardsPerCarry, rushTouchdowns, fumbles, fumblesLost
    case targets, receptions, receivingYards, yardsPerReception, receivingTouchdowns, catchRate
    case tackles, soloTackles, tacklesForLoss, sacks, pressures, defensiveInterceptions, passesDefended, forcedFumbles
    case fieldGoals, fieldGoalAttempts, fieldGoalPercentage, longestFieldGoal, extraPoints, extraPointAttempts
    case punts, puntYards, puntAverage, netPuntAverage, puntsInsideTwenty
    case kickReturns, kickReturnYards, kickReturnAverage, puntReturns, puntReturnYards, puntReturnAverage, returnTouchdowns

    public var id: String { rawValue }

    /// Header text, short enough for a narrow column.
    public var short: String {
        switch self {
        case .completions: return "Cmp"
        case .attempts: return "Att"
        case .completionPercentage: return "Pct"
        case .passYards, .rushYards, .receivingYards, .puntYards: return "Yds"
        case .yardsPerAttempt: return "Y/A"
        case .passTouchdowns, .rushTouchdowns, .receivingTouchdowns, .returnTouchdowns: return "TD"
        case .interceptions, .defensiveInterceptions: return "Int"
        case .sacksTaken, .sacks: return "Sck"
        case .sackYards: return "SckY"
        case .passerRating: return "Rate"
        case .rushes: return "Att"
        case .yardsPerCarry, .yardsPerReception: return "Avg"
        case .fumbles: return "Fum"
        case .fumblesLost: return "Lost"
        case .targets: return "Tgt"
        case .receptions: return "Rec"
        case .catchRate: return "Ctch%"
        case .tackles: return "Tkl"
        case .soloTackles: return "Solo"
        case .tacklesForLoss: return "TFL"
        case .pressures: return "Prs"
        case .passesDefended: return "PD"
        case .forcedFumbles: return "FF"
        case .fieldGoals: return "FGM"
        case .fieldGoalAttempts: return "FGA"
        case .fieldGoalPercentage: return "Pct"
        case .longestFieldGoal: return "Lng"
        case .extraPoints: return "XPM"
        case .extraPointAttempts: return "XPA"
        case .punts: return "Punts"
        case .puntAverage: return "Avg"
        case .netPuntAverage: return "Net"
        case .puntsInsideTwenty: return "In20"
        case .kickReturns: return "KR"
        case .kickReturnYards: return "KR Yds"
        case .kickReturnAverage: return "KR Avg"
        case .puntReturns: return "PR"
        case .puntReturnYards: return "PR Yds"
        case .puntReturnAverage: return "PR Avg"
        }
    }

    /// The full name, for the player's line and for VoiceOver.
    public var title: String {
        switch self {
        case .completions: return "Completions"
        case .attempts: return "Pass attempts"
        case .completionPercentage: return "Completion percentage"
        case .passYards: return "Passing yards"
        case .yardsPerAttempt: return "Yards per attempt"
        case .passTouchdowns: return "Passing touchdowns"
        case .interceptions: return "Interceptions thrown"
        case .sacksTaken: return "Sacks taken"
        case .sackYards: return "Yards lost on sacks"
        case .passerRating: return "Passer rating"
        case .rushes: return "Carries"
        case .rushYards: return "Rushing yards"
        case .yardsPerCarry: return "Yards per carry"
        case .rushTouchdowns: return "Rushing touchdowns"
        case .fumbles: return "Fumbles"
        case .fumblesLost: return "Fumbles lost"
        case .targets: return "Targets"
        case .receptions: return "Receptions"
        case .receivingYards: return "Receiving yards"
        case .yardsPerReception: return "Yards per reception"
        case .receivingTouchdowns: return "Receiving touchdowns"
        case .catchRate: return "Catch rate"
        case .tackles: return "Tackles"
        case .soloTackles: return "Solo tackles"
        case .tacklesForLoss: return "Tackles for loss"
        case .sacks: return "Sacks"
        case .pressures: return "Pressures"
        case .defensiveInterceptions: return "Interceptions"
        case .passesDefended: return "Passes defended"
        case .forcedFumbles: return "Forced fumbles"
        case .fieldGoals: return "Field goals made"
        case .fieldGoalAttempts: return "Field goal attempts"
        case .fieldGoalPercentage: return "Field goal percentage"
        case .longestFieldGoal: return "Longest field goal"
        case .extraPoints: return "Extra points made"
        case .extraPointAttempts: return "Extra point attempts"
        case .punts: return "Punts"
        case .puntYards: return "Punting yards"
        case .puntAverage: return "Gross punting average"
        case .netPuntAverage: return "Net punting average"
        case .puntsInsideTwenty: return "Punts inside the 20"
        case .kickReturns: return "Kickoff returns"
        case .kickReturnYards: return "Kickoff return yards"
        case .kickReturnAverage: return "Kickoff return average"
        case .puntReturns: return "Punt returns"
        case .puntReturnYards: return "Punt return yards"
        case .puntReturnAverage: return "Punt return average"
        case .returnTouchdowns: return "Return touchdowns"
        }
    }

    /// True for a rate, which needs a qualifying volume before it ranks a player.
    public var isRate: Bool {
        switch self {
        case .completionPercentage, .yardsPerAttempt, .passerRating, .yardsPerCarry, .yardsPerReception, .catchRate,
             .fieldGoalPercentage, .puntAverage, .netPuntAverage, .kickReturnAverage, .puntReturnAverage:
            return true
        default: return false
        }
    }

    /// True when fewer is better, so the table's first sort on it is ascending.
    public var lowerIsBetter: Bool {
        [.interceptions, .sacksTaken, .sackYards, .fumbles, .fumblesLost].contains(self)
    }

    /// The value on a line. Nil when the line did not record it (an older save) or a rate has no attempts.
    public func value(_ line: PlayerLine) -> Double? {
        func ratio(_ top: Int, _ bottom: Int, scale: Double = 1) -> Double? {
            bottom > 0 ? Double(top) / Double(bottom) * scale : nil
        }
        switch self {
        case .completions: return Double(line.completions)
        case .attempts: return Double(line.attempts)
        case .completionPercentage: return ratio(line.completions, line.attempts, scale: 100)
        case .passYards: return Double(line.passYards)
        case .yardsPerAttempt: return ratio(line.passYards, line.attempts)
        case .passTouchdowns: return Double(line.passTD)
        case .interceptions: return Double(line.interceptions)
        case .sacksTaken: return Double(line.sacksTaken)
        case .sackYards: return line.sackLoss.map { Double($0.yards) }
        case .passerRating: return line.passerRating
        case .rushes: return Double(line.rushes)
        case .rushYards: return Double(line.rushYards)
        case .yardsPerCarry: return ratio(line.rushYards, line.rushes)
        case .rushTouchdowns: return Double(line.rushTD)
        case .fumbles: return line.contactFumbles.map { Double($0.fumbles) }
        case .fumblesLost: return line.contactFumbles.map { Double($0.lost) }
        case .targets: return Double(line.targets)
        case .receptions: return Double(line.catches)
        case .receivingYards: return Double(line.receivingYards)
        case .yardsPerReception: return ratio(line.receivingYards, line.catches)
        case .receivingTouchdowns: return Double(line.receivingTD)
        case .catchRate: return ratio(line.catches, line.targets, scale: 100)
        case .tackles: return line.recordedTackles.map { _ in Double(line.tackleCount) }
        case .soloTackles: return line.recordedTackles.map { Double($0.solo) }
        case .tacklesForLoss: return line.lossTackles.map { Double($0.total) }
        case .sacks: return line.defensiveSacks
        case .pressures: return Double(line.pressures)
        case .defensiveInterceptions: return line.interceptionsMade.map(Double.init)
        case .passesDefended:
            guard line.passBreakups != nil || line.interceptionsMade != nil else { return nil }
            return Double((line.passBreakups ?? 0) + (line.interceptionsMade ?? 0))
        case .forcedFumbles: return line.contactFumbles.map { Double($0.forced) }
        case .fieldGoals: return Double(line.fieldGoals)
        case .fieldGoalAttempts: return Double(line.fieldGoalAttempts)
        case .fieldGoalPercentage: return ratio(line.fieldGoals, line.fieldGoalAttempts, scale: 100)
        case .longestFieldGoal: return line.fieldGoals > 0 ? line.kickScoring?.longestFieldGoal.map(Double.init) : nil
        case .extraPoints: return line.kickScoring.map { Double($0.extraPoints) }
        case .extraPointAttempts: return line.kickScoring.map { Double($0.extraPointAttempts) }
        case .punts: return Double(line.punting?.punts ?? 0)
        case .puntYards: return Double(line.punting?.yards ?? 0)
        case .puntAverage: return line.punting.flatMap { ratio($0.yards, $0.punts) }
        case .netPuntAverage: return line.punting.flatMap { ratio($0.net, $0.punts) }
        case .puntsInsideTwenty: return Double(line.punting?.insideTwenty ?? 0)
        case .kickReturns: return Double(line.kickReturnLine.attempts)
        case .kickReturnYards: return Double(line.kickReturnLine.yards)
        case .kickReturnAverage: return ratio(line.kickReturnLine.yards, line.kickReturnLine.attempts)
        case .puntReturns: return Double(line.puntReturnLine.attempts)
        case .puntReturnYards: return Double(line.puntReturnLine.yards)
        case .puntReturnAverage: return ratio(line.puntReturnLine.yards, line.puntReturnLine.attempts)
        case .returnTouchdowns: return Double(line.kickReturnLine.touchdowns + line.puntReturnLine.touchdowns)
        }
    }

    /// The value as the table prints it. An unrecorded count or a rate with no attempts prints as an en dash.
    public func text(_ line: PlayerLine) -> String {
        guard let value = value(line) else { return StatColumn.unrecorded }
        switch self {
        case .completionPercentage, .catchRate, .fieldGoalPercentage, .yardsPerAttempt, .yardsPerCarry,
             .yardsPerReception, .puntAverage, .netPuntAverage, .kickReturnAverage, .puntReturnAverage, .passerRating:
            return String(format: "%.1f", value)
        case .sacks:
            return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
        default:
            return String(Int(value.rounded()))
        }
    }

    /// What the table shows for a statistic that was not recorded.
    public static let unrecorded = "\u{2013}"
}

extension PlayerLine {
    /// Every tackle the player was credited on: solo, primary with help, and assists.
    var tackleCount: Int {
        guard let tackles = recordedTackles else { return 0 }
        return tackles.solo + tackles.withAssist + tackles.assists
    }

    var kickReturnLine: ReturnLine { returnBreakdown?.kickoffs ?? ReturnLine() }
    var puntReturnLine: ReturnLine { returnBreakdown?.punts ?? ReturnLine() }

    /// The NFL passer rating, from 0 to 158.3. Nil with no attempts.
    public var passerRating: Double? {
        guard attempts > 0 else { return nil }
        let att = Double(attempts)
        func clamp(_ value: Double) -> Double { min(2.375, max(0, value)) }
        let a = clamp((Double(completions) / att - 0.3) * 5)
        let b = clamp((Double(passYards) / att - 3) * 0.25)
        let c = clamp(Double(passTD) / att * 20)
        let d = clamp(2.375 - Double(interceptions) / att * 25)
        return (a + b + c + d) / 6 * 100
    }
}

/// One player's line in a season stat table.
public struct SeasonStatRow: Identifiable {
    public let id: Int
    public let name: String
    public let position: Position?
    /// Clubs whose games make up the line, in the order he played for them where known.
    public let clubs: [Int]
    public let line: PlayerLine
    /// The player as he is filed now, when he is still in the league or its retired archive.
    public let athlete: Athlete?
}

/// One season of a player's own statistics.
public struct PlayerStatSeason: Identifiable {
    public var id: Int { year }
    public let year: Int
    public let clubs: [Int]
    public let line: PlayerLine

    /// The seasons' lines added together.
    public static func total(_ seasons: [PlayerStatSeason]) -> PlayerLine {
        var line = PlayerLine()
        for season in seasons { line.add(season.line) }
        return line
    }
}

/// A sorted season stat table, with the volume a rate needs to rank among qualified players.
public struct SeasonStatTable {
    public let rows: [SeasonStatRow]
    /// The minimum volume for a rate sort, with the column it counts. Nil when every row qualifies.
    public let qualifier: (column: StatColumn, minimum: Int)?

    /// Rows ranked by the column. A rate ranks qualified players first. Ties keep the higher volume, then the lower id.
    public func sorted(by column: StatColumn, ascending: Bool) -> [SeasonStatRow] {
        let isRate = column.isRate
        let keys = rows.map { (qualified: !isRate || qualifies($0), value: column.value($0.line)) }
        let order = rows.indices.sorted { first, second in
            let a = keys[first], b = keys[second]
            if a.qualified != b.qualified { return a.qualified }
            switch (a.value, b.value) {
            case let (x?, y?) where x != y: return ascending ? x < y : x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default:
                let a = rows[first], b = rows[second]
                if a.line.snaps != b.line.snaps { return a.line.snaps > b.line.snaps }
                return a.id < b.id
            }
        }
        return order.map { rows[$0] }
    }

    /// Whether a row meets the rate qualifier.
    public func qualifies(_ row: SeasonStatRow) -> Bool {
        guard let qualifier else { return true }
        return (qualifier.column.value(row.line) ?? 0) >= Double(qualifier.minimum)
    }
}

public extension Career {
    /// Seasons with recorded regular-season statistics, newest first.
    var statSeasons: [Int] { statSeasons(checkingCancellation: {}) }

    /// Find the year's options without reading retired pages whose complete range is already known.
    func statSeasons(checkingCancellation: () throws -> Void) rethrows -> [Int] {
        try checkingCancellation()
        var years = Set(history.map(\.year))
        if let histories = historyArchive.active {
            for rows in histories.values {
                try checkingCancellation()
                years.formUnion(rows.lazy.map(\.year))
            }
        }
        if !statistics.isEmpty { years.insert(year) }
        for entry in historyArchive.filed.values {
            try checkingCancellation()
            let (span, overflow) = entry.lastYear.subtractingReportingOverflow(entry.firstYear)
            if !overflow, span >= 0, span < years.count,
               (entry.firstYear...entry.lastYear).allSatisfy(years.contains) { continue }
            if let rows = entry.read() { years.formUnion(rows.lazy.map(\.year)) }
        }
        return years.sorted(by: >)
    }

    /// The league's (or one club's) regular-season table for a stat group, in one season or across every season
    /// on file when `season` is nil. A traded player's line counts only his games for that club.
    func seasonStatTable(_ group: StatGroup, season: Int?, club: Int? = nil) -> SeasonStatTable {
        seasonStatTable(group, season: season, club: club, checkingCancellation: {})
    }

    /// Stops a superseded table read before opening another player's archived record.
    func seasonStatTable(_ group: StatGroup, season: Int?, club: Int? = nil,
                         checkingCancellation: () throws -> Void) rethrows -> SeasonStatTable {
        let snapshot = try seasonStatsSnapshot(season, club: club, group: group, checkingCancellation: checkingCancellation)
        return Self.statTable(group, rows: snapshot.rows, games: snapshot.games)
    }

    internal func seasonStatsSnapshot(_ season: Int?, club: Int?, group: StatGroup? = nil,
                                      checkingCancellation: () throws -> Void)
        rethrows -> (rows: [SeasonStatRow], games: Int) {
        try checkingCancellation()
        let people = currentPersonnel()
        var recordedYears = Set(history.map(\.year))
        var liveAlreadyFiled: Set<Int> = []
        var lines: [Int: (line: PlayerLine, clubs: [Int], position: Position?, name: String?)] = [:]
        func include(_ id: Int, _ season: (line: PlayerLine, clubs: [Int]), position: Position?, name: String?) {
            var entry = lines[id] ?? (PlayerLine(), [], position, name)
            entry.line.add(season.line)
            for team in season.clubs where !entry.clubs.contains(team) { entry.clubs.append(team) }
            if entry.position == nil { entry.position = position }
            if entry.name == nil { entry.name = name }
            lines[id] = entry
        }
        try historyArchive.visit(in: season, while: {
            try checkingCancellation()
            return true
        }) { id, seasons in
            if season == nil || season == year {
                recordedYears.formUnion(seasons.lazy.map(\.year))
                if seasons.last?.year == year { liveAlreadyFiled.insert(id) }
            }
            for row in seasons.reversed() where season == nil || row.year == season {
                if let part = Self.statPart(line: row.line, club: row.club, splits: row.splits, scope: club) {
                    include(id, part, position: row.position, name: row.name)
                }
            }
        }
        if season == nil || season == year {
            for (id, line) in statistics where !liveAlreadyFiled.contains(id) {
                try checkingCancellation()
                let splits = teamStatistics?.compactMapValues { $0[id] }
                let current = people[id].flatMap { $0.club >= 0 ? $0.club : nil }
                if let part = Self.statPart(line: line, club: current, splits: splits, scope: club) {
                    include(id, part, position: people[id]?.player.position, name: people[id]?.player.name)
                }
            }
        }
        try checkingCancellation()
        if let group { lines = lines.filter { group.includes($0.value.line) } }
        var retiredByID: [Int: Athlete] = [:]
        for retired in retirees ?? [] where lines[retired.id] != nil && people[retired.id] == nil {
            try checkingCancellation()
            retiredByID[retired.id] = retired.athlete
        }
        var rows: [SeasonStatRow] = []
        for (id, entry) in lines {
            try checkingCancellation()
            let athlete = people[id]?.player ?? retiredByID[id]
            rows.append(SeasonStatRow(id: id, name: athlete?.name ?? entry.name ?? "Former player",
                                      position: season == nil ? (athlete?.position ?? entry.position) : (entry.position ?? athlete?.position),
                                      clubs: entry.clubs, line: entry.line, athlete: athlete))
        }
        return (rows, regularSeasonGamesOnFile(season, archived: recordedYears))
    }

    internal static func statTable(_ group: StatGroup, rows: [SeasonStatRow], games: Int) -> SeasonStatTable {
        let qualifier = group.qualifyingVolumePerGame.flatMap { rule -> (column: StatColumn, minimum: Int)? in
            guard games > 0 else { return nil }
            return (rule.column, Int((rule.perGame * Double(games)).rounded(.up)))
        }
        return SeasonStatTable(rows: rows, qualifier: qualifier)
    }

    /// A player's regular-season lines, one per season, oldest first.
    func playerStatSeasons(_ id: Int) -> [PlayerStatSeason] {
        let seasons = priorSeasons(id)
        var rows = seasons.map { season in
            PlayerStatSeason(year: season.year, clubs: season.splits.map { $0.keys.sorted() } ?? [season.club], line: season.line)
        }
        if seasons.last?.year != year, let line = statistics[id] {
            let splits = teamStatistics?.compactMapValues { $0[id] } ?? [:]
            let current = currentPersonnel()[id].flatMap { $0.club >= 0 ? $0.club : nil }
            rows.append(PlayerStatSeason(year: year, clubs: splits.isEmpty ? current.map { [$0] } ?? [] : splits.keys.sorted(), line: line))
        }
        return rows.sorted { $0.year < $1.year }
    }

    /// The line a season contributes to a table scoped to one club, or the whole line for the league.
    private static func statPart(line: PlayerLine, club: Int?, splits: [Int: PlayerLine]?, scope: Int?) -> (line: PlayerLine, clubs: [Int])? {
        let filed = splits.flatMap { $0.isEmpty ? nil : $0 }
        guard let scope else {
            return (line, filed.map { $0.keys.sorted() } ?? club.map { [$0] } ?? [])
        }
        if let filed { return filed[scope].map { ($0, [scope]) } }
        return club == scope ? (line, [scope]) : nil
    }

    /// Regular-season games the busiest club has played in a season, or across every season on file.
    private func regularSeasonGamesOnFile(_ season: Int?, archived: Set<Int>) -> Int {
        let fullSeason = 17
        let current: Int = {
            var played: [Int: Int] = [:]
            for game in schedule where game.week <= 18 && game.played {
                played[game.home, default: 0] += 1
                played[game.away, default: 0] += 1
            }
            return played.values.max() ?? 0
        }()
        if let season {
            return season == year && !archived.contains(year) ? current : fullSeason
        }
        let past = archived.subtracting([year]).count * fullSeason
        return past + (archived.contains(year) ? fullSeason : current)
    }
}

/// A leaderboard category: one count from one stat group.
public struct StatLeaderCategory: Identifiable, Hashable {
    public let group: StatGroup
    public let column: StatColumn
    public var id: String { column.rawValue }
    public var title: String { column.title }

    /// The categories a leaders page shows, offense first.
    public static let all: [StatLeaderCategory] = [
        .init(group: .passing, column: .passYards), .init(group: .passing, column: .passTouchdowns),
        .init(group: .rushing, column: .rushYards), .init(group: .rushing, column: .rushTouchdowns),
        .init(group: .receiving, column: .receptions), .init(group: .receiving, column: .receivingYards),
        .init(group: .receiving, column: .receivingTouchdowns),
        .init(group: .defense, column: .tackles), .init(group: .defense, column: .sacks),
        .init(group: .defense, column: .defensiveInterceptions), .init(group: .defense, column: .passesDefended),
        .init(group: .kicking, column: .fieldGoals), .init(group: .returns, column: .kickReturnYards),
    ]
}

/// One category's leaders.
public struct StatLeaderList: Identifiable {
    public let category: StatLeaderCategory
    public let rows: [SeasonStatRow]
    public var id: String { category.id }
}

public extension Career {
    /// The top players in each leader category for a season (nil for every season on file), league-wide or for one
    /// club. A category with no recorded value above zero is left out.
    func statLeaders(season: Int?, club: Int? = nil, count: Int = 3) -> [StatLeaderList] {
        statLeaders(season: season, club: club, count: count, checkingCancellation: {})
    }

    /// Stops a superseded leaders read during the archive scan or before sorting another category.
    func statLeaders(season: Int?, club: Int? = nil, count: Int = 3,
                     checkingCancellation: () throws -> Void) rethrows -> [StatLeaderList] {
        let snapshot = try seasonStatsSnapshot(season, club: club, checkingCancellation: checkingCancellation)
        var tables: [StatGroup: SeasonStatTable] = [:]
        return try StatLeaderCategory.all.compactMap { category in
            try checkingCancellation()
            let table = tables[category.group]
                ?? Self.statTable(category.group, rows: snapshot.rows.filter { category.group.includes($0.line) },
                                  games: snapshot.games)
            tables[category.group] = table
            let rows = table.sorted(by: category.column, ascending: false)
                .filter { (category.column.value($0.line) ?? 0) > 0 }.prefix(count)
            return rows.isEmpty ? nil : StatLeaderList(category: category, rows: Array(rows))
        }
    }
}
