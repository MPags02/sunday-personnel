import SwiftUI

/// The guide in three tables (#493): where each job is done, what each term means, and how careers are kept.
struct GameGuide: View {
    private enum Area: String, CaseIterable, Identifiable {
        case go = "Where to go", terms = "Glossary", saves = "Saves"
        var id: Self { self }
    }

    @Environment(\.openHelpRoute) private var openHelpRoute
    @State private var area = Area.go
    @State private var replaying = false

    var body: some View {
        SetupScreen {
            Picker("Guide", selection: $area) {
                ForEach(Area.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("guide-areas")
            switch area {
            case .go:
                WhereToGoTable(open: openHelpRoute)
                if openHelpRoute == nil {
                    SetupCard {
                        Text("Take a job to open these screens. The question mark on each tab brings this table back.")
                            .font(.footnote).foregroundStyle(Color.primary)
                    }
                }
                Button { replaying = true } label: { SetupLinkLabel(title: "Replay the welcome tour") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("replay-welcome-tour")
            case .terms:
                GlossaryTable()
            case .saves:
                SetupHeading(title: "Saves")
                SetupTileRow {
                    SetupTile(value: "Automatic", label: "After every decision and week")
                    SetupTile(value: "1 backup", label: "The previous save, for recovery")
                    SetupTile(value: "On device", label: "Careers and notes stay on this iPhone")
                }
                SetupHeading(title: "Move a career")
                SetupTileRow {
                    SetupTile(value: "Export", label: "Share button on a saved career")
                    SetupTile(value: "Import", label: "Careers list, Import career")
                }
                SetupHeading(title: "Privacy and support")
                SetupCard {
                    Link("Privacy policy", destination: URL(string: "https://github.com/MPags02/sunday-personnel/blob/main/docs/privacy.md")!)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    Divider()
                    Link("Get support on GitHub", destination: URL(string: "https://github.com/MPags02/sunday-personnel/issues")!)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
        }
        .navigationTitle("Game guide")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $replaying) { WelcomeTour() }
    }
}
