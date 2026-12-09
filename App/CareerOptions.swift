import SwiftUI

struct CareerOptions: View {
    @EnvironmentObject var store: FrontOffice

    var body: some View {
        SetupScreen {
            if let career = store.career {
                SetupHeading(title: "This career")
                SetupTileRow {
                    SetupTile(value: career.effectiveSettings.difficulty.name, label: "Difficulty")
                    SetupTile(value: career.isJobSecure ? "Guaranteed" : "Reviewed by the owner", label: "Job security")
                }
                // League rules and the League editor (#279) go here, as tiles and one button.
                SetupCard {
                    SetupKicker(title: "Owner")
                    if career.effectiveSettings.sandbox {
                        LabeledContent("Job security", value: "Guaranteed in Sandbox")
                            .frame(minHeight: 44)
                    } else {
                        Toggle("Guaranteed job security", isOn: Binding(get: { store.career?.isJobSecure ?? false },
                            set: { flag in store.edit { $0.staffOffice?.secureJob = flag } }))
                            .frame(minHeight: 44)
                    }
                }
            }
            SetupCard {
                SetupKicker(title: "Stop a multiweek sim for")
                option("Starting player injury", \.starterInjury)
                Divider()
                option("Incoming trade offer", \.tradeCalls)
                Divider()
                option("Scouting time for a pinned player", \.scoutingUpdates)
            }
            AppearanceSection()
            SetupHeading(title: "Help")
            NavigationLink { GameGuide() } label: { SetupLinkLabel(title: "Game guide") }
                .buttonStyle(.plain)
            if store.career != nil {
                SetupHeading(title: "Leave")
                Button { store.closeCareer() } label: {
                    SetupLinkLabel(title: "Save and exit to careers", symbol: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("exit-to-careers")
                Text("Every change is saved as you make it, so nothing is lost by leaving.")
                    .font(.caption).foregroundStyle(Color.secondary)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func option(_ title: String, _ key: WritableKeyPath<AdvancePreferences, Bool>) -> some View {
        Toggle(title, isOn: Binding(get: { (store.career?.advancePreferences ?? AdvancePreferences())[keyPath: key] },
                                    set: { flag in
            store.edit {
                var prefs = $0.advancePreferences ?? AdvancePreferences()
                prefs[keyPath: key] = flag
                $0.advancePreferences = prefs
            }
        }))
        .frame(minHeight: 44)
    }
}
