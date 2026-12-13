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

    /// The one primary action and the selected chip (#528, Michael's pick): club green in Light, lime in Dark,
    /// where club green sat at about 1.3:1 on a dark card. Its label is `prominentLabel`.
    static let primaryFill = pair(light: 0x113D33, dark: 0xC4E67D)

    /// The game field and the marks drawn on it (#479). The field is the same green in both appearances, so
    /// these are single colors chosen to read on it.
    static let turf = Color(red: 0.12, green: 0.36, blue: 0.23)
    static let fieldRun = Color(red: 0.77, green: 0.90, blue: 0.49)
    static let fieldPass = Color(red: 0.56, green: 0.82, blue: 1)
    static let fieldLoss = Color(red: 1, green: 0.54, blue: 0.36)
    static let lineToGain = Color(red: 1, green: 0.85, blue: 0.3)
    static let ball = Color(red: 0.54, green: 0.29, blue: 0.16)

    /// The shared colors of the redesigned screens (#479-#496), one set for every screen.
    /// The club green of cards and pinned bars, and the lime and mist that read on it. The same in both appearances.
    static let clubGreen = pair(light: 0x113D33, dark: 0x113D33)
    static let lime = pair(light: 0xC4E67D, dark: 0xC4E67D)
    static let mist = pair(light: 0xB9CFC6, dark: 0xB9CFC6)
    /// Good news on the page: a win, a rise, a signing.
    static let gain = pair(light: 0x1B6B3A, dark: 0xC4E67D)
    /// Bad news on the page: a loss, a drop, a refusal, a warning.
    static let alert = pair(light: 0xA8401C, dark: 0xFF8A5C)
    /// Bad news on the club green or the field, where the page color is too dark.
    static let alertOnGreen = fieldLoss
    /// A marked line or pin: the line to gain on a chart, a pinned prospect, a counteroffer.
    static let marker = pair(light: 0x8A6A00, dark: 0xFFD84D)
    /// Gold and green chips and their text, as on the 90+ and 85+ rating chips.
    static let goldFill = pair(light: 0xFBEFC2, dark: 0x3D3310)
    static let goldInk = pair(light: 0x6B5200, dark: 0xF3D56B)
    static let greenFill = pair(light: 0xD5F0DF, dark: 0x143526)
    static let greenInk = pair(light: 0x0E5A44, dark: 0x9FE0B9)
    /// A small label under a figure on a card. The system's secondary gray reads at about 3.4:1 on a white card,
    /// short of the 4.5:1 small text needs; these read above 6:1 in both appearances.
    static let quietInk = pair(light: 0x5E5E63, dark: 0xB4B4B9)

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
        case .elite: Palette.goldFill
        case .star: Palette.greenFill
        case .starter: Palette.pair(light: 0xDBECF5, dark: 0x14303F)
        case .regular: Color(uiColor: .tertiarySystemFill)
        }
    }

    var ink: Color {
        switch self {
        case .elite: Palette.goldInk
        case .star: Palette.greenInk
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

/// The one chevron a row shows: the weight and color of the system's navigation chevron. A row that opens another
/// screen shows it pointing right; a row that expands in place turns it down when open.
private struct RowChevron: View {
    let expanded: Bool
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color(uiColor: .tertiaryLabel))
            .rotationEffect(.degrees(expanded ? 90 : 0))
            .accessibilityHidden(true)
    }
}

private struct RowDisclosureButton<Label: View>: View {
    @Binding var isExpanded: Bool
    let minimumHeight: CGFloat?
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
        } label: {
            HStack(spacing: 8) {
                label()
                Spacer(minLength: 8)
                RowChevron(expanded: isExpanded)
            }
            .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(isExpanded ? "Expanded" : "Collapsed"))
    }
}

/// A disclosure header followed by sibling list rows. Menus, fields and links keep their own hit targets.
struct RowDisclosure<Label: View, Content: View>: View {
    @State private var expandedLocally = false
    private let expansion: Binding<Bool>?
    private let headerIdentifier: String?
    private let content: () -> Content
    private let label: Label

    init(isExpanded: Binding<Bool>? = nil, headerIdentifier: String? = nil,
         @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        expansion = isExpanded
        self.headerIdentifier = headerIdentifier
        self.content = content
        self.label = label()
    }

    @ViewBuilder var body: some View {
        let isExpanded = expansion ?? $expandedLocally
        let header = RowDisclosureButton(isExpanded: isExpanded, minimumHeight: 44) { label }
        if let headerIdentifier { header.accessibilityIdentifier(headerIdentifier) }
        else { header }
        if isExpanded.wrappedValue { content() }
    }
}

extension RowDisclosure where Label == Text {
    init(_ title: LocalizedStringKey, isExpanded: Binding<Bool>? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(title) }
    }
}

/// Read-only details can expand within their header row.
struct RowDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            RowDisclosureButton(isExpanded: configuration.$isExpanded, minimumHeight: nil) {
                configuration.label
            }
            if configuration.isExpanded {
                configuration.content
            }
        }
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

// MARK: Large text (#530)

/// A table column at a design width that widens with the reader's text size. Growth stops at 1.4 times the
/// design width so a row of several columns still fits the screen; the text's own scale floor covers the rest.
private struct ScaledColumn: ViewModifier {
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    let width: CGFloat
    let alignment: Alignment

    func body(content: Content) -> some View {
        content.frame(width: width * min(scale, 1.4), alignment: alignment)
    }
}

/// A system font at a design point size that still follows the reader's text size, for small marks that have
/// no text style of their own. Growth stops at 1.5 times the design size because these sit in fixed cells.
private struct ScaledSystemFont: ViewModifier {
    @ScaledMetric(relativeTo: .caption2) private var scale: CGFloat = 1
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content.font(.system(size: size * min(scale, 1.5), weight: weight))
    }
}

extension View {
    /// A fixed table column that follows the text size. Use it on a header and its cells alike so they stay aligned.
    func scaledColumn(_ width: CGFloat, _ alignment: Alignment = .center) -> some View {
        modifier(ScaledColumn(width: width, alignment: alignment))
    }

    /// `.font(.system(size:weight:))` that follows the text size.
    func scaledSystemFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View {
        modifier(ScaledSystemFont(size: size, weight: weight))
    }
}
