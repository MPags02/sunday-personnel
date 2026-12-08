import SwiftUI

/// Whether this iPhone has shown the welcome tour (#449). Like the appearance choice it belongs to the device,
/// so it lives in UserDefaults and never enters a save file. UI tests pass `-welcomeTourSeen YES` at launch.
enum WelcomeTourSetting {
    static let storageKey = "welcomeTourSeen"
}

/// A four-step introduction for a new GM, each step a table or a picture (#493). Every step can be skipped,
/// and the Game guide replays it.
struct WelcomeTour: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var step = 0

    static let count = 4

    var body: some View {
        NavigationStack {
            SetupScreen {
                Text("Step \(step + 1) of \(Self.count)")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.primary)
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("welcome-step")
                Text(title)
                    .font(.system(.title, design: .serif).weight(.bold)).foregroundStyle(Color.primary)
                    .padding(.horizontal, 4)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                    .accessibilityIdentifier("welcome-title")
                page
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
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        ForEach(0..<Self.count, id: \.self) { index in
                            Capsule().fill(index <= step ? Color.accentColor : Color(uiColor: .tertiarySystemFill))
                                .frame(width: 22, height: 4)
                        }
                    }
                    .accessibilityHidden(true)
                    HStack(spacing: 8) {
                        if step > 0 {
                            Button { move(-1) } label: {
                                Text("Back").font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                    .frame(width: 96).frame(minHeight: 48)
                                    .background(Color(uiColor: .tertiarySystemFill),
                                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .accessibilityIdentifier("welcome-back")
                        }
                        Button { step == Self.count - 1 ? dismiss() : move(1) } label: {
                            SetupBarLabel(title: step == Self.count - 1 ? "Start" : "Next")
                        }
                        .accessibilityIdentifier("welcome-next")
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16).padding(.vertical, 8).background(.bar)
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
        default: "What the numbers mean"
        }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case 0:
            SetupTileRow {
                TourList(title: "You decide",
                         items: ["Signings", "Releases", "Trades", "The draft", "Coaches and scouts", "Depth chart order"],
                         prominent: true)
                TourList(title: "Coaches decide", items: ["Schemes", "Package lineups", "Every play call"], prominent: false)
            }
            SetupTileRow {
                SetupTile(value: "A target", label: "The owner sets")
                SetupTile(value: "A deadline", label: "And judges you after")
            }
        case 1:
            SetupCard {
                TourRow(mark: .number(1), title: "Season", detail: "18 weeks, then the playoffs")
                Divider()
                TourRow(mark: .number(2), title: "Season review", detail: "Owner verdict · keep or replace staff")
                Divider()
                TourRow(mark: .number(3), title: "Retention", detail: "Extend or tag expiring players")
                Divider()
                TourRow(mark: .number(4), title: "Free agency", detail: "Bid against 31 clubs")
                Divider()
                TourRow(mark: .number(5), title: "Draft", detail: "7 rounds · pick or trade")
                Divider()
                TourRow(mark: .number(6), title: "Training camp", detail: "Position battles · cut to 53")
            }
            SetupCard {
                Text("The calendar moves only when you advance it.").font(.footnote).foregroundStyle(Color.primary)
            }
        case 2:
            SetupCard {
                TourRow(mark: .symbol("briefcase"), title: "Office", detail: "This week · owner goal · advance")
                Divider()
                TourRow(mark: .symbol("person.3"), title: "Team", detail: "Depth chart · roster")
                Divider()
                TourRow(mark: .symbol("person.text.rectangle"), title: "Personnel",
                        detail: "Contracts · free agents · trades · draft")
                Divider()
                TourRow(mark: .symbol("football"), title: "Game day", detail: "Box score · film")
                Divider()
                TourRow(mark: .symbol("list.number"), title: "League", detail: "Standings · leaders · history")
            }
            SetupCard {
                TourRow(mark: .symbol("questionmark.circle"), title: "Help on every tab",
                        detail: "Where to go for each job · every term explained")
            }
        default:
            SetupTileRow {
                TourChip(chips: ["84"], read: false, title: "Your players", detail: "Exact, from the day they join")
                TourChip(chips: ["63–67"], read: true, title: "Everyone else", detail: "Your staff's read. It can be wrong.")
            }
            SetupCard {
                TourTier(chip: "90", name: "All-Pro", count: "About 1 a club")
                Divider()
                TourTier(chip: "85", name: "Pro Bowl", count: "About 3 a club")
                Divider()
                TourTier(chip: "80", name: "Strong starter", count: "About 8 a club")
                Divider()
                TourTier(chip: "75", name: "Typical regular", count: "League middle")
            }
        }
    }
}

/// A short list under a heading: what the GM decides, or what the coaches decide.
private struct TourList: View {
    let title: String
    let items: [String]
    let prominent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title.uppercased()).font(.caption2.weight(.bold))
                .foregroundStyle(prominent ? Palette.lime : Color.secondary)
            ForEach(items, id: \.self) { item in
                Text(verbatim: item).font(.subheadline.weight(.semibold))
                    .foregroundStyle(prominent ? Color.white : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(prominent ? Palette.clubGreen : Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// One line of a tour table: a number or a symbol, a name and a few words.
private struct TourRow: View {
    enum Mark {
        case number(Int), symbol(String)
    }
    let mark: Mark
    let title, detail: String

    var body: some View {
        HStack(spacing: 10) {
            Group {
                switch mark {
                case .number(let number):
                    Text(verbatim: String(number)).font(.footnote.weight(.bold)).monospacedDigit()
                        .foregroundStyle(Color.white)
                        .frame(width: 28, height: 28).background(Palette.clubGreen, in: Circle())
                case .symbol(let name):
                    Image(systemName: name).font(.title3).foregroundStyle(Color.accentColor).frame(width: 28)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
                Text(verbatim: detail).font(.footnote).foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A rating chip as a screen draws it, with what it means.
private struct TourChip: View {
    let chips: [String]
    /// True when the chips are staff reads.
    let read: Bool
    let title, detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) { ForEach(chips, id: \.self) { RatingChip(text: $0, read: read) } }.accessibilityHidden(true)
            Text(verbatim: title).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
            Text(verbatim: detail).font(.footnote).foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// One rung of the rating ladder.
private struct TourTier: View {
    let chip, name, count: String

    var body: some View {
        HStack(spacing: 10) {
            RatingChip(text: chip, read: false).accessibilityHidden(true)
            Text(verbatim: name).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
            Spacer(minLength: 4)
            Text(verbatim: count).font(.footnote).monospacedDigit().foregroundStyle(Color.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(chip) or better: \(name). \(count)."))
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
