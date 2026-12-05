import SwiftUI

struct CareerOptions: View {
    @EnvironmentObject var store: FrontOffice
    var body: some View {
        Form {
            NavigationLink("Game guide") { GameGuide() }
            Section("Owner") {
                Toggle("Guaranteed job security", isOn: Binding(get: { store.career?.staffOffice?.secureJob ?? false },
                    set: { flag in store.edit { $0.staffOffice?.secureJob = flag } }))
            }
            Section("Stop a multiweek sim for") {
                option("Starting player injury", \.starterInjury)
                option("Incoming trade offer", \.tradeCalls)
                option("Scouting time for a pinned player", \.scoutingUpdates)
            }
            AppearanceSection()
        }.navigationTitle("Career options").navigationBarTitleDisplayMode(.inline)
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
