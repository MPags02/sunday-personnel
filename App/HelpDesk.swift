import SwiftUI

// Help that stays reachable after the first run (#493): a question mark on each of the five tabs opens the
// "Where to go" table and the glossary. Every row of the table opens the screen it names.

/// The five tabs of a club, so help can switch to one.
enum ClubTab: String, Hashable {
    case office = "Office", team = "Team", personnel = "Personnel", gameDay = "Game day", league = "League"
}

/// One job a GM looks for, and the screen that does it.
enum HelpRoute: String, CaseIterable, Identifiable, Hashable {
    case starters, scout, advance, film, freeAgents, extend, trade, prospects, payroll, cutdown, staff, standings
    case schedule, news, records, reserve
    case security

    var id: Self { self }

    var task: String {
        switch self {
        case .starters: "Set my starters"
        case .scout: "Scout this week's opponent"
        case .advance: "Advance the week"
        case .film: "See the box score and film"
        case .freeAgents: "Sign a free agent"
        case .extend: "Extend or tag a player"
        case .trade: "Make a trade"
        case .prospects: "Pin and scout a prospect"
        case .payroll: "Check contracts and the cap"
        case .cutdown: "Cut down the roster in camp"
        case .staff: "Replace a coach or scout"
        case .standings: "Check standings and leaders"
        case .schedule: "See the schedule"
        case .news: "Read league news and moves"
        case .records: "Look up records and history"
        case .reserve: "Manage injured reserve and waivers"
        case .security: "Change settings or appearance"
        }
    }

    var tab: ClubTab {
        switch self {
        case .starters: .team
        case .scout, .advance, .cutdown, .staff, .security: .office
        case .film: .gameDay
        case .freeAgents, .extend, .trade, .prospects, .payroll, .reserve: .personnel
        case .standings, .schedule, .news, .records: .league
        }
    }

    /// The screen inside the tab, when the job is not on the tab's first screen.
    var screen: String? {
        switch self {
        case .scout: "Matchup brief"
        case .freeAgents: "Free agents"
        case .extend: "Payroll"
        case .trade: "Trade desk"
        case .prospects: "Draft board"
        case .payroll: "Payroll"
        case .cutdown: "Opening roster"
        case .staff: "Staff"
        case .security: "Settings"
        case .schedule: "Schedule"
        case .news: "League wire"
        case .records: "League almanac"
        case .reserve: "Reserve lists"
        case .starters, .advance, .film, .standings: nil
        }
    }
}

private struct OpenHelpRouteKey: EnvironmentKey {
    static let defaultValue: ((HelpRoute) -> Void)? = nil
}

extension EnvironmentValues {
    /// Opens the screen for a help row. Set by the club's tabs; nil before a job is taken.
    var openHelpRoute: ((HelpRoute) -> Void)? {
        get { self[OpenHelpRouteKey.self] }
        set { self[OpenHelpRouteKey.self] = newValue }
    }
}

/// "I want to / Go to": every row is a button once a club's tabs exist.
struct WhereToGoTable: View {
    /// Called with the chosen row. Nil shows the table without links, as on the Careers list's Game guide.
    let open: ((HelpRoute) -> Void)?
    /// Why a row cannot open its screen right now, such as the camp cutdown during the season (#524).
    var blocked: (HelpRoute) -> String? = { _ in nil }

    var body: some View {
        SetupCard {
            HStack {
                SetupKicker(title: "I want to")
                Spacer(minLength: 8)
                SetupKicker(title: "Go to")
            }
            ForEach(HelpRoute.allCases) { route in
                Divider()
                if let open {
                    let reason = blocked(route)
                    Button { open(route) } label: { row(route, linked: reason == nil, reason: reason) }
                        .buttonStyle(.plain)
                        .disabled(reason != nil)
                        .accessibilityIdentifier("help-route-\(route.rawValue)")
                } else {
                    row(route, linked: false)
                }
            }
        }
    }

    private func row(_ route: HelpRoute, linked: Bool, reason: String? = nil) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: route.task).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: route.tab.rawValue).font(.footnote.weight(.bold))
                    .foregroundStyle(linked ? Color.accentColor : Color.primary)
                if let detail = reason ?? route.screen {
                    Text(verbatim: detail).font(.caption).foregroundStyle(Color.secondary)
                        .multilineTextAlignment(.trailing)
                }
            }
            if linked {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.secondary).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: route.task))
        .accessibilityValue(Text(verbatim: [route.tab.rawValue, reason ?? route.screen].compactMap { $0 }.joined(separator: ", ")))
    }
}

/// The help sheet behind the question mark on each tab.
struct HelpDesk: View {
    private enum Area: String, CaseIterable, Identifiable {
        case go = "Where to go", terms = "Glossary"
        var id: Self { self }
    }

    @Environment(\.dismiss) private var dismiss
    let open: (HelpRoute) -> Void
    var blocked: (HelpRoute) -> String? = { _ in nil }
    @State private var area = Area.go

    var body: some View {
        NavigationStack {
            SetupScreen {
                Picker("Help", selection: $area) {
                    ForEach(Area.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("help-areas")
                switch area {
                case .go: WhereToGoTable(open: open, blocked: blocked)
                case .terms: GlossaryTable()
                }
            }
            .navigationTitle("Help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct HelpDeskButton: ViewModifier {
    @Binding var showing: Bool

    func body(content: Content) -> some View {
        content.toolbar {
            // Trailing, so the first button of a navigation bar stays the back button or the screen's own.
            ToolbarItem(placement: .topBarTrailing) {
                Button { showing = true } label: { Image(systemName: "questionmark.circle") }
                    .accessibilityLabel("Help")
                    .accessibilityIdentifier("help-desk")
            }
        }
    }
}

extension View {
    /// Adds the help question mark to a tab's first screen.
    func helpDeskButton(_ showing: Binding<Bool>) -> some View { modifier(HelpDeskButton(showing: showing)) }
}
