import SwiftUI

/// Colors the roster moves screens share (#494). Each is a light and dark pair.
enum MoveInk {
    static let green = Palette.pair(light: 0x113D33, dark: 0x113D33)
    static let up = Palette.pair(light: 0x1B6B3A, dark: 0xC4E67D)
    static let down = Palette.pair(light: 0xA33A12, dark: 0xFF8A5C)
}

typealias MoveFigure = (label: String, value: String)

extension Career {
    /// A club's name for a row. The personnel index files free agents and waived players under club -1.
    func moveAffiliation(_ club: Int) -> String {
        clubs.indices.contains(club) ? clubs[club].name : "Free agent"
    }
}

/// The club green card of headline figures at the top of a roster moves screen (#494).
struct MoveFigures: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let items: [MoveFigure]

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { cells }
            } else {
                HStack(alignment: .top, spacing: 10) { cells }
            }
        }
        .foregroundStyle(Color.white)
        .padding(.vertical, 6)
        .listRowBackground(MoveInk.green)
    }

    private var cells: some View {
        ForEach(items.indices, id: \.self) { index in
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: items[index].value)
                    .font(.system(.title3, design: .serif).weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(verbatim: items[index].label).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(items[index].label) \(items[index].value)"))
        }
    }
}

/// A player's overall in a table. A known rating is the filled tier chip. A staff read is always inside a
/// dashed outline, even when the read is a single number, so an estimate never looks like a known rating.
struct MoveChip: View {
    let text: String
    var read = false

    @ViewBuilder var body: some View {
        if read, Int(text) != nil {
            Text(verbatim: text)
                .font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1)
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .frame(minWidth: 38)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
                .fixedSize()
        } else {
            RatingChip(range: text)
        }
    }
}

/// One right-aligned figure column of a roster moves table.
struct MoveColumn {
    let title: String
    let width: CGFloat

    init(_ title: String, _ width: CGFloat = 56) {
        self.title = title
        self.width = width
    }
}

/// The headings over a roster moves table. `chipIndex` places the overall chip among the figure columns.
struct MoveHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    let title: String
    var chip: String? = "Ovr"
    var chipWidth: CGFloat = 44
    var chipIndex = 0
    var columns: [MoveColumn] = []
    /// Space the rows keep at the trailing edge for a chevron, a menu or a button.
    var trailing: CGFloat = 0

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                Text(verbatim: title)
            } else {
                HStack(spacing: 6) {
                    Text(verbatim: title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(0...columns.count, id: \.self) { index in
                        if index == chipIndex, let chip {
                            Text(verbatim: chip).lineLimit(1).frame(width: chipWidth * scale)
                        }
                        if index < columns.count {
                            Text(verbatim: columns[index].title).lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: columns[index].width * scale, alignment: .trailing)
                        }
                    }
                }
                .padding(.trailing, trailing)
            }
        }
        .font(.caption)
        .textCase(nil)
    }
}

/// One player's row in a roster moves table: face, name, a short line under it, the overall chip and
/// right-aligned figures. At accessibility text sizes the figures stack under the name as labeled text.
struct MoveRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    let athlete: Athlete?
    let career: Career
    var affiliation = ""
    let name: String
    let detail: String
    /// A short status ahead of the detail, such as "Protected".
    var mark: String? = nil
    /// A second short line, such as the staff's reason for a rating change.
    var note: String? = nil
    let overall: String?
    var read = false
    var chipWidth: CGFloat = 44
    var chipIndex = 0
    var columns: [MoveColumn] = []
    var values: [String] = []
    var tints: [Color?] = []

    var body: some View {
        let line = mark.map { "\($0) · \(detail)" } ?? detail
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: name).font(.headline).foregroundStyle(Color.primary)
                    Text(verbatim: line).font(.subheadline).foregroundStyle(Color.secondary)
                    if let note { Text(verbatim: note).font(.subheadline).foregroundStyle(Color.secondary) }
                    if let overall { MoveChip(text: overall, read: read) }
                    if !figures.isEmpty {
                        Text(verbatim: figures.joined(separator: "\u{00A0}· ")).font(.subheadline).foregroundStyle(Color.primary)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    if let athlete { PlayerHeadshot(athlete: athlete, career: career, affiliation: affiliation) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: line).font(.caption2.weight(mark == nil ? .regular : .semibold))
                            .foregroundStyle(mark == nil ? Color.secondary : Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                        if let note {
                            Text(verbatim: note).font(.caption2).foregroundStyle(Color.secondary).lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(0...columns.count, id: \.self) { index in
                        if index == chipIndex, let overall {
                            MoveChip(text: overall, read: read).frame(width: chipWidth * scale)
                        }
                        if index < columns.count {
                            Text(verbatim: index < values.count ? values[index] : "")
                                .font(.caption.weight(.semibold)).monospacedDigit()
                                .foregroundStyle((index < tints.count ? tints[index] : nil) ?? Color.primary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: columns[index].width * scale, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name), \(line)"))
        .accessibilityValue(Text(verbatim: ([overall.map { "\($0) overall" }, note].compactMap { $0 } + figures).joined(separator: ", ")))
    }

    /// Each figure with its heading, for the stacked layout and for VoiceOver.
    private var figures: [String] {
        columns.indices.compactMap { index in
            guard index < values.count, !values[index].isEmpty else { return nil }
            return "\(columns[index].title) \(values[index])"
        }
    }
}
