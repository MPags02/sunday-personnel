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

/// The three choices, one row each, so every title stays readable at accessibility text sizes. The section
/// header names the setting, so the picker's own label row is hidden but still read by VoiceOver.
struct AppearanceSection: View {
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    var body: some View {
        Section {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .accessibilityIdentifier("appearance-picker")
        } header: {
            Text("Appearance")
        } footer: {
            Text("Applies to this iPhone only. System follows the iPhone's Light or Dark setting.")
        }
    }
}

struct AppearanceSettings: View {
    var body: some View {
        Form { AppearanceSection() }.navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
    }
}
