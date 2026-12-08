import SwiftUI

/// The player's Light or Dark choice. It belongs to this iPhone, not to a career, so it lives in
/// UserDefaults and never enters a save file.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let storageKey = "appearance"

    var id: Self { self }
    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The three choices as cards, each with a small picture of the screen it gives (#493). The selected card
/// carries the selected trait, so VoiceOver and the UI tests read the choice.
struct AppearanceSection: View {
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system

    var body: some View {
        SetupHeading(title: "Appearance · this iPhone only")
        SetupTileRow {
            ForEach(AppAppearance.allCases) { choice in
                let selected = appearance == choice
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                Button { appearance = choice } label: {
                    VStack(spacing: 8) {
                        AppearanceSwatch(choice: choice).frame(width: 54, height: 76).accessibilityHidden(true)
                        HStack(spacing: 4) {
                            if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                            Text(choice.title).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
                    .overlay { shape.strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // One element per card: the button itself carries the label and the selected trait.
                .accessibilityLabel(Text(choice.title))
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// A small picture of a screen in Light, Dark, or half of each for System.
private struct AppearanceSwatch: View {
    let choice: AppAppearance

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        HStack(spacing: 0) {
            if choice != .dark { half(ground: Color(white: 0.95), card: Color.white) }
            if choice != .light { half(ground: Color(white: 0.05), card: Color(white: 0.17)) }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.secondary, lineWidth: 1) }
    }

    private func half(ground: Color, card: Color) -> some View {
        VStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3).fill(Palette.clubGreen).frame(height: 18)
            RoundedRectangle(cornerRadius: 3).fill(card).frame(height: 10)
            RoundedRectangle(cornerRadius: 3).fill(card).frame(height: 10)
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 3).fill(Palette.clubGreen).frame(height: 9)
        }
        .padding(5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ground)
    }
}

struct AppearanceSettings: View {
    var body: some View {
        SetupScreen { AppearanceSection() }
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
    }
}
