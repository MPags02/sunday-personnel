import SwiftUI
import UIKit

/// Colors for the designed parts of the app (#280). Every color is a light and dark pair, so a screen that
/// uses them follows the iPhone's appearance and the player's Appearance setting.
enum Palette {
    static func pair(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) })
    }

    /// Label on a `.borderedProminent` button tinted with PitchAccent. White on the dark appearance's light green
    /// reads at about 1.5:1, so the dark appearance uses the club green instead (about 8:1) (#361).
    static let prominentLabel = pair(light: 0xFFFFFF, dark: 0x113D33)

    private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// Where a known overall sits on the league's rating scale: about one 90 a club, three 85s and eight 80s.
enum RatingTier {
    case elite, star, starter, regular

    init(overall: Int) {
        switch overall {
        case 90...: self = .elite
        case 85...: self = .star
        case 80...: self = .starter
        default: self = .regular
        }
    }

    var fill: Color {
        switch self {
        case .elite: Palette.pair(light: 0xFBEFC2, dark: 0x3D3310)
        case .star: Palette.pair(light: 0xD5F0DF, dark: 0x143526)
        case .starter: Palette.pair(light: 0xDBECF5, dark: 0x14303F)
        case .regular: Color(uiColor: .tertiarySystemFill)
        }
    }

    var ink: Color {
        switch self {
        case .elite: Palette.pair(light: 0x6B5200, dark: 0xF3D56B)
        case .star: Palette.pair(light: 0x0E5A44, dark: 0x9FE0B9)
        case .starter: Palette.pair(light: 0x1D5C7A, dark: 0x9FD0EA)
        case .regular: .primary
        }
    }
}

/// A club's overall for a player, set apart from his name. A known rating is a filled chip in its tier's
/// color. A staff read is a range inside a dashed outline, so an estimate never looks like a known rating.
/// The number carries the meaning; the color only repeats it.
struct RatingChip: View {
    /// "81" for a known rating, "63–67" for a read.
    let range: String

    var body: some View {
        let tier = Int(range).map(RatingTier.init(overall:))
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        // Word joiners keep both ends of a range on one line.
        Text(verbatim: range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
            .font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1)
            .foregroundStyle(tier?.ink ?? Color.primary)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .frame(minWidth: 38)
            .background {
                if let tier { shape.fill(tier.fill) }
                else { shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
            }
            .fixedSize()
    }
}

/// Applies `Palette.prominentLabel` to an enabled prominent button's label. A disabled button keeps the
/// system's disabled color.
private struct ProminentLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if isEnabled { content.foregroundStyle(Palette.prominentLabel) } else { content }
    }
}

extension View {
    func prominentLabel() -> some View { modifier(ProminentLabel()) }
}

// MARK: - Consistency pass (#287)

extension View {
    /// The title of a screen pushed from another one. Every detail screen uses the compact inline title, so the same
    /// kind of screen reads the same whichever tab it was opened from. Tab roots keep the large title.
    func roomTitle(_ titleKey: LocalizedStringKey) -> some View {
        navigationTitle(titleKey).navigationBarTitleDisplayMode(.inline)
    }

    @_disfavoredOverload
    func roomTitle<S: StringProtocol>(_ title: S) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }

    /// A tab's first screen: the large title, unless the same view is also pushed from elsewhere.
    func tabTitle(_ titleKey: LocalizedStringKey, isRoot: Bool = true) -> some View {
        navigationTitle(titleKey).navigationBarTitleDisplayMode(isRoot ? .large : .inline)
    }

    @_disfavoredOverload
    func tabTitle<S: StringProtocol>(_ title: S, isRoot: Bool = true) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(isRoot ? .large : .inline)
    }
}

/// The one chevron a row shows: the weight and color of the system's navigation chevron. A row that opens another
/// screen shows it pointing right; a row that expands in place turns it down when open.
struct RowChevron: View {
    var expanded = false
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color(uiColor: .tertiaryLabel))
            .rotationEffect(.degrees(expanded ? 90 : 0))
            .accessibilityHidden(true)
    }
}

/// Expanding rows draw the same chevron as navigation rows, so a list never mixes two weights or colors (#287).
struct RowDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { configuration.isExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    // A plain button keeps the label in its own colors, such as a LabeledContent's secondary value.
                    configuration.label
                    Spacer(minLength: 8)
                    RowChevron(expanded: configuration.isExpanded)
                }
                // The list row already gives the 44pt target; no extra height, so it matches a navigation row.
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(configuration.isExpanded ? "Expanded" : "Collapsed"))
            if configuration.isExpanded {
                configuration.content
            }
        }
    }
}

/// A row that does something rather than going somewhere: the club tint with a leading symbol, and no chevron.
struct ActionRowLabel: View {
    let title: String
    let systemImage: String
    var body: some View {
        Label { Text(title) } icon: { Image(systemName: systemImage).accessibilityHidden(true) }
    }
}

extension Font {
    /// A club's name where the club is the subject of the row or screen (#287).
    static func clubName(_ style: Font.TextStyle = .headline) -> Font {
        .system(style, design: .serif).weight(.semibold)
    }
}
