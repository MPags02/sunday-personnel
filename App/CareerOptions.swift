import SwiftUI

struct CareerOptions: View {
    @EnvironmentObject var store: FrontOffice
    var body: some View {
        Form {
            NavigationLink("Game guide") { GameGuide(rules: store.career?.leagueRules ?? .standard) }
            Section {
                LabeledContent("Rules", value: store.career?.leagueRules.summary ?? LeagueRules.standard.summary)
                NavigationLink("League editor") { LeagueEditorRoom() }
                    .accessibilityIdentifier("league-editor")
            } header: {
                Text("League")
            } footer: {
                Text("The editor changes players, staff and clubs, and shows true ratings while you use it.")
            }
            Section("Owner") {
                if let career = store.career {
                    LabeledContent("Difficulty", value: career.effectiveSettings.difficulty.name)
                    if career.effectiveSettings.sandbox {
                        LabeledContent("Job security", value: "Guaranteed in Sandbox")
                    } else {
                        Toggle("Guaranteed job security", isOn: Binding(get: { store.career?.isJobSecure ?? false },
                            set: { flag in store.edit { $0.staffOffice?.secureJob = flag } }))
                    }
                }
            }
            Section("Stop a multiweek sim for") {
                option("Starting player injury", \.starterInjury)
                option("Incoming trade offer", \.tradeCalls)
                option("Scouting time for a pinned player", \.scoutingUpdates)
            }
            AppearanceSection()
        }.navigationTitle("Career options")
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
    }
}
