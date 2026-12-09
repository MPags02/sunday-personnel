import SwiftUI

// Shared pieces of the first-run screens (#493): the careers list, new career, job offers, the interview,
// the welcome tour, the game guide and career options. They follow the live game view's look (#479):
// rounded cards on the grouped background, a club green card for the headline figures, serif club names,
// small caps headings and one pinned action.

/// A scrolling column of cards on the grouped background.
struct SetupScreen<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) { content() }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

/// A rounded card on the grouped background.
struct SetupCard<Content: View>: View {
    var padding: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// A small caps heading above a group of cards. It sits on the grouped background, where the system's
/// secondary gray is too faint in Light, so it uses the primary color.
struct SetupHeading: View {
    let title: String

    var body: some View {
        Text(verbatim: title.uppercased())
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6).padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A small caps label inside a card.
struct SetupKicker: View {
    let title: String

    var body: some View {
        Text(verbatim: title.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Palette.quietInk)
    }
}

/// One figure with its label underneath, as a card.
struct SetupTile: View {
    let value, label: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: value).font(.system(.headline, design: .serif)).monospacedDigit()
                .foregroundStyle(tint).lineLimit(2).minimumScaleFactor(0.7)
            Text(verbatim: label).font(.caption).foregroundStyle(Palette.quietInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Tiles side by side, stacked at accessibility text sizes.
struct SetupTileRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: () -> Content

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout { content() }
    }
}

/// The club green card with the headline figures of a screen.
struct SetupHero: View {
    struct Figure: Identifiable {
        let label, value: String
        var id: String { label }
    }
    let figures: [Figure]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(figures) { figure in
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: figure.label.uppercased()).font(.caption2.weight(.bold))
                        .foregroundStyle(Color.white.opacity(0.8))
                    Text(verbatim: figure.value).font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Color.white).lineLimit(3).minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.clubGreen, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// The label of the one action pinned above the bottom edge.
struct SetupBarLabel: View {
    let title: String

    var body: some View {
        Text(verbatim: title).font(.headline).foregroundStyle(Palette.prominentLabel)
            .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Palette.primaryFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// A secondary action drawn as a card, such as Import career.
struct SetupLinkLabel: View {
    let title: String
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(verbatim: title).multilineTextAlignment(.center)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

extension View {
    /// Pins one action above the bottom edge, over a bar.
    func setupBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            bar().buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 8).background(.bar)
        }
    }
}

/// A player in a first-run table: his portrait, position and name, the observing club's overall for him,
/// one line of figures and an optional trailing value.
struct SetupPlayerRow: View {
    let portrait: PlayerPortrait
    var tag: String? = nil
    let name: String
    let range: String
    var detail: String? = nil
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            PlayerPortraitView(portrait: portrait).frame(width: 36, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let tag {
                    Text(verbatim: tag.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.primary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                Text(verbatim: name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !detail.isEmpty {
                    Text(verbatim: detail).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                RatingChip(range: range)
                if let trailing {
                    Text(verbatim: trailing).font(.footnote.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Color.primary).multilineTextAlignment(.trailing)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
