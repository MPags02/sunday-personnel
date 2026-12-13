import SwiftUI

// Shared pieces for the screens that still had the old grouped-list look (#529): a small tone tag, a thin
// bar, a range bar, a fact row, a tile grid, a person's green card and a two-column comparison table.
// They follow the live game view's look (#479) and take their colors from `Palette`.

/// Which way a fact leans. The tag's words carry the meaning; the color only repeats it.
enum SheetTone {
    case good, bad, plain, info

    var fill: Color {
        switch self {
        case .good: Palette.greenFill
        case .bad: Palette.pair(light: 0xFBE3D8, dark: 0x3A2418)
        case .plain: Color(uiColor: .tertiarySystemFill)
        case .info: Palette.pair(light: 0xDBECF5, dark: 0x14303F)
        }
    }

    var ink: Color {
        switch self {
        case .good: Palette.greenInk
        case .bad: Palette.pair(light: 0x8A2F12, dark: 0xFFB08F)
        case .plain: Color.primary
        case .info: Palette.pair(light: 0x1D5C7A, dark: 0x9FD0EA)
        }
    }
}

/// A short word in a tinted box, such as "Strength" or "New system".
struct SheetTag: View {
    let text: String
    var tone = SheetTone.plain

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.weight(.bold)).lineLimit(1)
            .foregroundStyle(tone.ink)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(tone.fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .fixedSize()
    }
}

/// A thin bar from 0 to 1, with an optional tick, such as the owner's target on the season's pace.
struct SheetBar: View {
    let value: Double
    var mark: Double? = nil
    var tint: Color = Color("PitchAccent")
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule().fill(tint).frame(width: max(4, box.size.width * min(1, max(0, value))))
                if let mark {
                    Rectangle().fill(Palette.marker).frame(width: 2, height: height + 6)
                        .offset(x: box.size.width * min(1, max(0, mark)) - 1)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height + 6)
        .accessibilityHidden(true)
    }
}

/// A scouted range drawn on the 50 to 99 rating scale.
struct SheetRangeBar: View {
    let low, high: Int

    var body: some View {
        GeometryReader { box in
            let start = CGFloat(min(99, max(50, low)) - 50) / 49
            let end = CGFloat(min(99, max(50, high)) - 50) / 49
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule().fill(Color("PitchAccent"))
                    .frame(width: max(6, box.size.width * (end - start)))
                    .offset(x: box.size.width * start)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// One fact on a card: a quiet label, then its value, with an optional tag in place of plain words.
/// At accessibility text sizes the value drops under the label.
struct SheetFact: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let label, value: String
    var tone: SheetTone? = nil
    var strong = false
    /// Draws the value in the alert color, such as a budget that is overdrawn.
    var alert = false

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            Text(verbatim: label).font(.subheadline)
                .foregroundStyle(strong ? Color.primary : Color.secondary)
                .fontWeight(strong ? .semibold : .regular)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            if let tone {
                SheetTag(text: value, tone: tone)
            } else {
                Text(verbatim: value)
                    .font(strong ? Font.system(.title3, design: .serif).bold() : Font.subheadline.weight(.semibold))
                    .monospacedDigit().foregroundStyle(alert ? Palette.alert : Color.primary)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: value))
    }
}

/// A fact with a bar beside its figure, such as a pass rate.
struct SheetBarFact: View {
    let label: String
    let value: Double
    let text: String
    var tint: Color = Color("PitchAccent")

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: label).font(.subheadline).foregroundStyle(Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            SheetBar(value: value, tint: tint).frame(width: 90)
            Text(verbatim: text).font(.subheadline.weight(.semibold)).monospacedDigit()
                .frame(minWidth: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: text))
    }
}

/// A staff sentence led by a tag that says what kind of note it is.
struct SheetNote: View {
    let tag: String
    var tone = SheetTone.plain
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SheetTag(text: tag, tone: tone)
            Text(verbatim: text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(tag). \(text)"))
    }
}

/// One labelled figure in a tile grid. `good` colors the value: the gain color when true, the alert color when false.
struct SheetTile: Identifiable {
    let label, value: String
    var good: Bool? = nil
    var identifier: String? = nil
    var id: String { label }
}

/// Figures two to a row, each over a small caps label. At accessibility text sizes they stack one to a row.
struct SheetTiles: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let tiles: [SheetTile]

    var body: some View {
        let columns = typeSize.isAccessibilitySize
            ? [GridItem(.flexible(), alignment: .topLeading)]
            : [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(tiles) { tile in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: tile.label.uppercased()).font(.caption2.weight(.bold))
                        .foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: tile.value).font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(tile.good.map { $0 ? Palette.gain : Palette.alert } ?? Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: tile.label))
                .accessibilityValue(Text(verbatim: tile.value))
                .accessibilityIdentifier(tile.identifier ?? "sheet-tile-\(tile.label)")
            }
        }
        .padding(.vertical, 2)
    }
}

/// The club green card that opens a person's screen: a face, a lime kicker, the serif name, one line under it,
/// something at the trailing edge (a rating chip) and a row of figures. Its text is always light.
struct SheetHero<Face: View, Trailing: View>: View {
    var kicker: String? = nil
    let name: String
    let detail: String
    var figures: [(label: String, value: String)] = []
    @ViewBuilder var face: () -> Face
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                face().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if let kicker {
                        Text(verbatim: kicker.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Palette.lime)
                    }
                    Text(verbatim: name).font(.system(.title3, design: .serif).bold()).foregroundStyle(Color.white)
                        .lineLimit(2).minimumScaleFactor(0.7)
                    if !detail.isEmpty {
                        Text(verbatim: detail).font(.footnote).foregroundStyle(Palette.mist)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                trailing()
            }
            .accessibilityElement(children: .combine)
            if !figures.isEmpty {
                Divider().overlay(Color.white.opacity(0.25))
                HStack(alignment: .top, spacing: 10) {
                    ForEach(figures.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: figures[index].value)
                                .font(.system(.title3, design: .serif).weight(.semibold)).monospacedDigit()
                                .foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.6)
                            Text(verbatim: figures[index].label).font(.caption2).foregroundStyle(Palette.mist)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "\(figures[index].label) \(figures[index].value)"))
                    }
                }
            }
        }
        .padding(.vertical, 6)
        // Chips and outlines take their dark-appearance colors on the green card.
        .environment(\.colorScheme, .dark)
        .listRowBackground(Palette.clubGreen)
    }
}

/// The headings over a two-column comparison: what the rows are, then the two names.
struct PairHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    let title, first, second: String
    var width: CGFloat = 74

    var body: some View {
        if !typeSize.isAccessibilitySize {
            HStack(spacing: 8) {
                Text(verbatim: title).frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: first).lineLimit(1).minimumScaleFactor(0.7).frame(width: width * scale, alignment: .trailing)
                Text(verbatim: second).lineLimit(1).minimumScaleFactor(0.7).frame(width: width * scale, alignment: .trailing)
            }
            .font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
            .accessibilityHidden(true)
        }
    }
}

/// One row of a two-column comparison. `leader` marks the better side (0 or 1) in the gain color; the spoken
/// row names both sides, so the color is never the only cue.
struct PairRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    let label: String
    var note: String? = nil
    let firstName, secondName: String
    let first, second: String
    var leader: Int? = nil
    var width: CGFloat = 74

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: label).font(.headline)
                    if let note { Text(verbatim: note).font(.footnote).foregroundStyle(Color.secondary) }
                    Text(verbatim: "\(firstName) \(first)").fontWeight(leader == 0 ? .bold : .regular)
                    Text(verbatim: "\(secondName) \(second)").fontWeight(leader == 1 ? .bold : .regular)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: label).font(.subheadline)
                        if let note {
                            Text(verbatim: note).font(.caption).foregroundStyle(Color.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    value(first, leads: leader == 0)
                    value(second, leads: leader == 1)
                }
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: "\(firstName) \(first), \(secondName) \(second)"
            + (leader.map { ". Better: \($0 == 0 ? firstName : secondName)" } ?? "")))
    }

    private func value(_ text: String, leads: Bool) -> some View {
        Text(verbatim: text).font(.subheadline.weight(leads ? .bold : .regular))
            .foregroundStyle(leads ? Palette.gain : Color.primary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: width * scale, alignment: .trailing)
    }
}
