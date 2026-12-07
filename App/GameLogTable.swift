import SwiftUI

/// The one player game log table (#487): a row per game with a column per stat, shared by every screen that
/// lists a player's games. Put `GameLogHeader`, then a `GameLogRow` per game, then `GameLogTotals` in a List section.
enum GameLogLayout {
    static let week: CGFloat = 26
    static let figure: CGFloat = 32
    static let spacing: CGFloat = 4

    static let insets = EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 10)

    static func weekText(_ week: Int) -> String {
        switch week {
        case 1...18: return String(week)
        case 19: return "WC"
        case 20: return "DIV"
        case 21: return "CONF"
        case 22: return "CH"
        default: return "-"
        }
    }
}

/// The figures of one table row, right-aligned under their headers.
private struct GameLogFigures: View {
    let columns: [GameLogFigure]
    let value: (GameLogFigure) -> Double?
    var marked: GameLogFigure?
    var bold = false

    var body: some View {
        ForEach(columns) { column in
            Text(verbatim: column.text(value(column)))
                .font(.footnote.weight(bold || column == marked ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(value(column) == nil ? Color.secondary : Color.primary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: GameLogLayout.figure, alignment: .trailing)
        }
    }
}

struct GameLogHeader: View {
    let columns: [GameLogFigure]
    var marked: GameLogFigure?
    /// True when the rows below are links, so the header leaves the same room for their arrow.
    var linked = true

    var body: some View {
        HStack(spacing: GameLogLayout.spacing) {
            Text("WK").frame(width: GameLogLayout.week, alignment: .leading)
            Text("GAME").frame(maxWidth: .infinity, alignment: .leading)
            ForEach(columns) { column in
                Text(verbatim: column.short)
                    .foregroundStyle(column == marked ? Color("PitchAccent") : Color.secondary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: GameLogLayout.figure, alignment: .trailing)
                    .accessibilityLabel(column.label)
            }
            if linked {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).hidden().accessibilityHidden(true)
            }
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(Color.secondary)
        .listRowInsets(GameLogLayout.insets)
        .listRowBackground(Color(.secondarySystemGroupedBackground))
    }
}

struct GameLogRow: View {
    let game: Career
    let week, club, home, away, homePoints, awayPoints: Int
    let figures: [GameLogFigure: Double]
    let columns: [GameLogFigure]
    var marked: GameLogFigure?

    init(game: Career, line: LeaderGameLine, columns: [GameLogFigure], marked: GameLogFigure? = nil) {
        self.game = game
        week = line.week
        club = line.club
        home = line.home
        away = line.away
        homePoints = line.homePoints
        awayPoints = line.awayPoints
        figures = line.figures
        self.columns = columns
        self.marked = marked
    }

    /// A playoff game, whose full box line is always on file.
    init(game: Career, playoff: PlayoffAppearance, columns: [GameLogFigure]) {
        self.game = game
        week = playoff.week
        club = playoff.club
        home = playoff.home
        away = playoff.away
        homePoints = playoff.homePoints
        awayPoints = playoff.awayPoints
        figures = playoff.player.line.gameLogFigures
        self.columns = columns
        marked = nil
    }

    private func shortClub(_ club: Int) -> String {
        guard game.clubs.indices.contains(club) else { return "Unrecorded" }
        return game.clubs[club].name.split(separator: " ").last.map(String.init) ?? game.clubs[club].name
    }

    var body: some View {
        let hosting = club == home
        let own = hosting ? homePoints : awayPoints
        let other = hosting ? awayPoints : homePoints
        let opponent = hosting ? away : home
        let result = own > other ? "W" : (own < other ? "L" : "T")
        HStack(spacing: GameLogLayout.spacing) {
            Text(verbatim: GameLogLayout.weekText(week))
                .font(.footnote.weight(.bold)).monospacedDigit().foregroundStyle(Color.secondary)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: GameLogLayout.week, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: (hosting ? "" : "@ ") + shortClub(opponent))
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.primary)
                HStack(spacing: 3) {
                    Text(verbatim: result).fontWeight(.bold)
                        .foregroundStyle(own > other ? Palette.gain : (own < other ? Palette.alert : Color.secondary))
                    Text(verbatim: "\(own)-\(other)").foregroundStyle(Color.secondary)
                }
                .font(.caption2).monospacedDigit()
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            GameLogFigures(columns: columns, value: { figures[$0] }, marked: marked)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(result: result, own: own, other: other, hosting: hosting, opponent: opponent))
    }

    private func spoken(result: String, own: Int, other: Int, hosting: Bool, opponent: Int) -> String {
        let where_ = "\(Career.weekName(week)), \(hosting ? "vs." : "at") \(game.clubs[opponent].name), \(result) \(own) to \(other)"
        let figures = columns.compactMap { column in
            figures[column].map { "\(column.label) \(column.text($0))" }
        }
        return ([where_] + figures).joined(separator: ", ")
    }
}

struct GameLogTotals: View {
    let count: Int
    let value: (GameLogFigure) -> Double?
    let columns: [GameLogFigure]
    var marked: GameLogFigure?
    var linked = true

    init(games: [LeaderGameLine], columns: [GameLogFigure], marked: GameLogFigure? = nil, linked: Bool = true) {
        count = games.count
        value = { games.total($0) }
        self.columns = columns
        self.marked = marked
        self.linked = linked
    }

    /// The totals of full box lines, such as a playoff record.
    init(count: Int, total: PlayerLine, columns: [GameLogFigure], linked: Bool = true) {
        self.count = count
        let figures = total.gameLogFigures
        value = { figures[$0] }
        self.columns = columns
        marked = nil
        self.linked = linked
    }

    var body: some View {
        HStack(spacing: GameLogLayout.spacing) {
            Text(verbatim: "\(count) G")
                .font(.footnote.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: GameLogLayout.week, alignment: .leading)
            Text("Total").font(.footnote.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading)
            GameLogFigures(columns: columns, value: value, marked: marked, bold: true)
            if linked {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).hidden().accessibilityHidden(true)
            }
        }
        .listRowInsets(GameLogLayout.insets)
        .listRowBackground(Color(.secondarySystemGroupedBackground))
        .accessibilityIdentifier("player-game-log-total")
    }
}
