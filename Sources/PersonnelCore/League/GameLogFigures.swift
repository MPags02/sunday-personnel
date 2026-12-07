import Foundation

/// One number in a player's single-game line. A game log is a table with one of these per column (#487).
public enum GameLogFigure: String, CaseIterable, Identifiable {
    case completions, attempts, passYards, passTouchdowns, interceptions
    case rushes, rushYards, rushTouchdowns
    case targets, receptions, receivingYards, receivingTouchdowns
    case tackles, tacklesForLoss, sacks, pressures, defensiveInterceptions, passesDefended
    case fieldGoals, fieldGoalAttempts, punts, puntsInsideTwenty
    case kickReturnYards, puntReturnYards
    case sacksAllowed, passBlockSnaps

    public var id: String { rawValue }

    /// Header text for a narrow column. Each is distinct, so one row can mix passing, rushing and receiving.
    public var short: String {
        switch self {
        case .completions: return "CMP"
        case .attempts: return "ATT"
        case .passYards: return "YDS"
        case .passTouchdowns: return "TD"
        case .interceptions: return "INT"
        case .rushes: return "CAR"
        case .rushYards: return "RUSH"
        case .rushTouchdowns: return "RTD"
        case .targets: return "TGT"
        case .receptions: return "REC"
        case .receivingYards: return "RECY"
        case .receivingTouchdowns: return "CTD"
        case .tackles: return "TKL"
        case .tacklesForLoss: return "TFL"
        case .sacks: return "SCK"
        case .pressures: return "PRS"
        case .defensiveInterceptions: return "INT"
        case .passesDefended: return "PD"
        case .fieldGoals: return "FGM"
        case .fieldGoalAttempts: return "FGA"
        case .punts: return "PUNT"
        case .puntsInsideTwenty: return "IN20"
        case .kickReturnYards: return "KRY"
        case .puntReturnYards: return "PRY"
        case .sacksAllowed: return "SKA"
        case .passBlockSnaps: return "PBS"
        }
    }

    /// The full name, read out by VoiceOver and shown in a column key.
    public var label: String {
        switch self {
        case .completions: return "Completions"
        case .attempts: return "Pass attempts"
        case .passYards: return "Passing yards"
        case .passTouchdowns: return "Passing touchdowns"
        case .interceptions: return "Interceptions thrown"
        case .rushes: return "Carries"
        case .rushYards: return "Rushing yards"
        case .rushTouchdowns: return "Rushing touchdowns"
        case .targets: return "Targets"
        case .receptions: return "Receptions"
        case .receivingYards: return "Receiving yards"
        case .receivingTouchdowns: return "Receiving touchdowns"
        case .tackles: return "Tackles"
        case .tacklesForLoss: return "Tackles for loss"
        case .sacks: return "Sacks"
        case .pressures: return "Pressures"
        case .defensiveInterceptions: return "Interceptions"
        case .passesDefended: return "Passes defended"
        case .fieldGoals: return "Field goals made"
        case .fieldGoalAttempts: return "Field goal attempts"
        case .punts: return "Punts"
        case .puntsInsideTwenty: return "Punts inside the 20"
        case .kickReturnYards: return "Kickoff return yards"
        case .puntReturnYards: return "Punt return yards"
        case .sacksAllowed: return "Sacks allowed"
        case .passBlockSnaps: return "Pass-blocking snaps"
        }
    }

    private static let passer: [GameLogFigure] = [.completions, .attempts, .passYards, .passTouchdowns, .interceptions, .rushYards]
    private static let runner: [GameLogFigure] = [.rushes, .rushYards, .rushTouchdowns, .receptions, .receivingYards]
    private static let receiver: [GameLogFigure] = [.targets, .receptions, .receivingYards, .receivingTouchdowns]
    private static let defender: [GameLogFigure] = [.tackles, .tacklesForLoss, .sacks, .pressures, .defensiveInterceptions, .passesDefended]
    private static let kicker: [GameLogFigure] = [.fieldGoals, .fieldGoalAttempts]
    private static let punter: [GameLogFigure] = [.punts, .puntsInsideTwenty]
    private static let blocker: [GameLogFigure] = [.sacksAllowed, .passBlockSnaps]
    private static let returner: [GameLogFigure] = [.kickReturnYards, .puntReturnYards]

    /// The column a leaderboard statistic is filed under, when the game log has one for it.
    public init?(_ stat: LeaderStat) {
        switch stat {
        case .passing: self = .passYards
        case .rushing: self = .rushYards
        case .receiving: self = .receivingYards
        case .sacksAllowed: self = .sacksAllowed
        case .sacks: self = .sacks
        case .tacklesForLoss: self = .tacklesForLoss
        case .pressures: self = .pressures
        case .defensiveInterceptions: self = .defensiveInterceptions
        case .passesDefended: self = .passesDefended
        case .fieldGoals: self = .fieldGoals
        case .puntsInside20: self = .puntsInsideTwenty
        case .kickReturnYards: self = .kickReturnYards
        case .puntReturnYards: self = .puntReturnYards
        case .touchdowns, .takeaways: return nil
        }
    }

    /// The columns of one player's game log: his position's set, or the set the opened statistic belongs to, or
    /// failing both the set his games filed the most in.
    public static func columns(for position: Position?, stat: LeaderStat? = nil, games: [LeaderGameLine]) -> [GameLogFigure] {
        var columns: [GameLogFigure]
        switch position {
        case .qb: columns = passer
        case .rb: columns = runner
        case .wr, .te: columns = receiver
        case .dt, .edge, .lb, .cb, .s: columns = defender
        case .k: columns = kicker
        case .p: columns = punter
        case .ot, .og, .c: columns = blocker
        case nil:
            let sets = [passer, runner, receiver, defender, kicker, punter, returner, blocker]
            let asked = stat.flatMap(GameLogFigure.init)
            let touchdowns = stat == .touchdowns ? runner : nil
            let takeaways = stat == .takeaways ? defender : nil
            func filed(_ set: [GameLogFigure]) -> Int {
                games.filter { game in set.contains { (game.figures[$0] ?? 0) != 0 } }.count
            }
            columns = asked.flatMap { figure in sets.first { $0.first == figure } ?? sets.first { $0.contains(figure) } }
                ?? touchdowns ?? takeaways
                ?? sets.max { filed($0) < filed($1) } ?? defender
        }
        if stat == .touchdowns, position != nil, position != .qb {
            for figure in [GameLogFigure.rushTouchdowns, .receivingTouchdowns] where !columns.contains(figure) {
                columns.append(figure)
            }
        }
        if let asked = stat.flatMap(GameLogFigure.init), !columns.contains(asked) { columns.append(asked) }
        return columns
    }

    /// A game's or a total's value as table text. Sacks keep their half.
    public func text(_ value: Double?) -> String {
        guard let value else { return "-" }
        return value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}

public extension Array where Element == LeaderGameLine {
    /// The totals row under a game log: each column's sum over the games that filed it.
    func total(_ figure: GameLogFigure) -> Double? {
        let filed = compactMap { $0.figures[figure] }
        return filed.isEmpty ? nil : filed.reduce(0, +)
    }
}
