import SwiftUI

/// A row's deciding numbers side by side, each under a short label (#458). At accessibility text sizes the
/// figures stack as labeled lines so none is squeezed.
struct FigureStrip: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let items: [(label: String, value: String)]

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(items.indices, id: \.self) { index in
                        Text(verbatim: "\(items[index].label) \(items[index].value)").font(.subheadline)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(items.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: items[index].label).font(.caption2).foregroundStyle(Color.secondary)
                            Text(verbatim: items[index].value).font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                }
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: items.map { "\($0.label) \($0.value)" }.joined(separator: ", ")))
    }
}

/// One game's or one season's statistics for a player as small tables (#461): a table for each group he
/// filed, his position's group first, with the same columns as the season stats screen.
struct StatLineTables: View {
    let line: PlayerLine
    let position: Position?
    /// What the row is, such as "Game" or "2027".
    let rowName: String

    var body: some View {
        ForEach(StatGroup.groups(for: position, lines: [line])) { group in
            FigureTable(columns: [group.label] + group.tableColumns.map(\.short),
                        rows: [[rowName] + group.tableColumns.map { $0.text(line) }])
                .accessibilityIdentifier("stat-line-\(group.rawValue)")
        }
    }
}
