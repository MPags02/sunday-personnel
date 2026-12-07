import SwiftUI

/// Whether this iPhone has shown the welcome tour (#449). Like the appearance choice it belongs to the device,
/// so it lives in UserDefaults and never enters a save file. UI tests pass `-welcomeTourSeen YES` at launch.
enum WelcomeTourSetting {
    static let storageKey = "welcomeTourSeen"
}

/// A five-step introduction for a new GM. Every step can be skipped, and the Game guide replays it.
struct WelcomeTour: View {
    let rules: LeagueRules
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var step = 0

    private static let count = 5

    init(rules: LeagueRules = .standard) {
        self.rules = rules
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Step \(step + 1) of \(Self.count)")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        .accessibilityIdentifier("welcome-step")
                    Text(title)
                        .font(.system(.title, design: .serif).weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleFocused)
                        .accessibilityIdentifier("welcome-title")
                    page
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 12)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if step < Self.count - 1 {
                        Button("Skip") { dismiss() }.accessibilityIdentifier("welcome-skip")
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 12) {
                    if step > 0 {
                        Button { move(-1) } label: { Text("Back").frame(maxWidth: .infinity, minHeight: 44) }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("welcome-back")
                    }
                    Button { step == Self.count - 1 ? dismiss() : move(1) } label: {
                        Text(step == Self.count - 1 ? "Start" : "Next").fontWeight(.semibold).prominentLabel()
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("welcome-next")
                }
                .padding(.horizontal).padding(.vertical, 6).background(.bar)
            }
        }
    }

    private func move(_ change: Int) {
        if reduceMotion { step += change } else { withAnimation(.easeInOut(duration: 0.2)) { step += change } }
        titleFocused = true
    }

    private var title: String {
        switch step {
        case 0: "You run the front office"
        case 1: "One football year"
        case 2: "Five rooms"
        case 3: "What you know and what you are told"
        default: "Help is always close"
        }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case 0:
            Text("You are the general manager of a pro football club. The owner hired you with a target and a deadline, and he will judge you against them.")
            TourPoint(symbol: "person.badge.plus", title: "Yours to decide",
                      text: "Signings, releases, trades, the draft, the coaching and scouting staff, and the order of your depth chart.")
            TourPoint(symbol: "sportscourt", title: "The coaches' job",
                      text: "Schemes, lineups for each package and every play call. You watch the result and decide who they get to work with.")
        case 1:
            Text("The calendar moves when you advance it. Each period asks for different decisions.")
            TourPoint(symbol: "football", title: "Season",
                      text: "\(rules.regularSeasonWeeks) weeks, then the playoffs. Check the matchup, handle injuries, work the waiver wire and trade before the deadline.")
            TourPoint(symbol: "person.2", title: "Season review",
                      text: "Hear the owner's verdict and keep or replace your coaches and scouts.")
            TourPoint(symbol: "signature", title: "Retention and free agency",
                      text: "Extend or tag your expiring players, then bid against 31 clubs for the rest.")
            TourPoint(symbol: "list.number", title: "Draft",
                      text: "Seven rounds. Pick from your board or trade the selection.")
            TourPoint(symbol: "figure.run", title: "Training camp",
                      text: "Watch the position battles, cut down to \(rules.activeRoster) players and set the depth chart for opening week.")
        case 2:
            Text("Once you take a job, the tabs along the bottom are your building.")
            TourPoint(symbol: "briefcase", title: "Office",
                      text: "This week's business, the owner's target and the button that advances the calendar.")
            TourPoint(symbol: "person.3", title: "Team",
                      text: "The depth chart. Tap a player for his file, or tap Edit to reorder starters and backups.")
            TourPoint(symbol: "person.text.rectangle", title: "Personnel",
                      text: "Contracts, free agents, the trade desk, the draft board and the reserve lists.")
            TourPoint(symbol: "football", title: "Game day",
                      text: "Film, box score and play-by-play from your latest game.")
            TourPoint(symbol: "list.number", title: "League",
                      text: "Standings, leaders, the schedule and league history.")
        case 3:
            Text("Every player has an overall from 25 to 99. How much of it you see depends on whose player he is.")
            ChipPoint(chips: ["84"], title: "Your players: known",
                      text: "A solid chip is exact. You know your own roster from the day a player joins.")
            ChipPoint(chips: ["63–67"], title: "Everyone else: a staff read",
                      text: "A dashed range is your scouts' estimate of a rival, free agent or prospect. Better scouts and more film narrow it, and it can still be wrong.")
            ChipPoint(chips: ["91", "86", "81"], title: "What the numbers mean",
                      text: "A 90 is an All-Pro, an 85 a Pro Bowl player and an 80 a strong starter. A typical regular sits in the mid 70s.")
        default:
            Text("You do not need to remember any of this.")
            TourPoint(symbol: "questionmark.circle", title: "On each screen",
                      text: "The question mark at the top explains the terms that screen uses, such as guaranteed money or waivers.")
            TourPoint(symbol: "book", title: "Game guide",
                      text: "Find it on the Careers list and in Career options. It holds the full glossary and can replay this tour.")
            Text("Start a career, compare the job offers and inspect each roster before you accept one.")
        }
    }
}

private struct TourPoint: View {
    let symbol, title, text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color("PitchAccent"))
                .frame(width: 32, alignment: .center).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ChipPoint: View {
    let chips: [String]
    let title, text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) { ForEach(chips, id: \.self) { RatingChip(range: $0) } }.accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Presents the tour once on this iPhone. The flag is read through `bool(forKey:)`, which also accepts the
/// YES or NO a launch argument supplies.
private struct WelcomeTourPresenter: ViewModifier {
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .onAppear { if !UserDefaults.standard.bool(forKey: WelcomeTourSetting.storageKey) { showing = true } }
            .sheet(isPresented: $showing, onDismiss: {
                UserDefaults.standard.set(true, forKey: WelcomeTourSetting.storageKey)
            }) { WelcomeTour() }
    }
}

extension View {
    func welcomeTourOnFirstLaunch() -> some View { modifier(WelcomeTourPresenter()) }
}
