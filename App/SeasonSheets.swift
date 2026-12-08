import SwiftUI

// The sheets that move the calendar (#495): a season step that needs a yes, and the advance to a chosen week.

/// One line of what a season step does.
struct StepFigure: Identifiable {
    enum Tone { case plain, notice, alert, good }
    let label, value: String
    var tone = Tone.plain
    var id: String { label }

    var color: Color {
        switch tone {
        case .plain: Color.primary
        case .notice: RatingTier.elite.ink
        case .alert: Palette.alertOnGreen
        case .good: Color.accentColor
        }
    }
}

/// The question, what happens as figures, the players it touches, and both answers pinned within thumb reach.
struct SeasonStepCard: View {
    let career: Career
    let club: Int
    let kicker, title: String
    let figures: [StepFigure]
    var playersTitle = ""
    var players: [Athlete] = []
    let confirmation, cancellation: String
    var destructive = false
    let confirm: () -> Void, cancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: kicker.uppercased()).font(.caption2.weight(.bold))
                        .foregroundStyle(destructive ? Palette.alertOnGreen : Color.secondary)
                    Text(verbatim: title).font(.system(.title2, design: .serif).bold()).accessibilityAddTraits(.isHeader)
                }
                DeskCard {
                    VStack(spacing: 0) {
                        ForEach(Array(figures.enumerated()), id: \.offset) { index, figure in
                            if index > 0 { Divider() }
                            HStack(spacing: 10) {
                                Text(verbatim: figure.label).font(.subheadline).foregroundStyle(Color.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(verbatim: figure.value).font(.subheadline.weight(.bold)).monospacedDigit()
                                    .foregroundStyle(figure.color).multilineTextAlignment(.trailing)
                            }
                            .frame(minHeight: 36)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: figure.label))
                            .accessibilityValue(Text(verbatim: figure.value))
                        }
                    }
                }
                if !players.isEmpty {
                    VStack(spacing: 0) {
                        DeskColumns(leading: playersTitle, trailing: [("Age", 32), ("Ovr", 64)])
                        ForEach(players) { player in
                            DeskPlayerRow(career: career, player: player, club: club, observer: club,
                                          figures: [(String(player.age), 32)])
                            Divider()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                Button(action: confirm) {
                    Text(verbatim: confirmation).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                        .foregroundStyle(destructive ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(destructive ? Palette.alertOnGreen : Palette.clubGreen, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Button(action: cancel) { DeskBarLabel(title: cancellation, prominent: false) }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.bar)
        }
        .presentationDetents(players.isEmpty ? [.medium, .large] : [.large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("season-step")
    }
}

/// Advance several weeks: tap the week to stop at, see what is played and where the calendar always stops,
/// and choose what else stops it.
struct AdvanceSheet: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let career: Career
    let club: Int
    @State private var target: Int

    init(career: Career, club: Int) {
        self.career = career
        self.club = club
        _target = State(initialValue: min(23, career.week + 4))
    }

    private static func name(_ week: Int) -> String { Career.weekName(week) }

    private static func mark(_ week: Int) -> String {
        week == 23 ? "REVIEW" : (playoffRoundMark(week) ?? String(week))
    }

    /// The club's games on the way. Later playoff rounds are not on the schedule until the round before is
    /// played, so a club still alive may play more than the count shows.
    private func gamesText(_ preview: AdvancePreview) -> String {
        guard career.week >= 19, preview.stops.isEmpty else { return String(preview.games) }
        let lastRound = career.schedule.map(\.week).max() ?? 18
        let playing = career.schedule.contains { $0.includes(club) && !$0.played && $0.week >= career.week }
        let onBye = career.week == 19 && PlayoffPicture(schedule: career.schedule, conference: club / 16).seed(for: club) == 1
        guard (playing || onBye), preview.destination > lastRound + 1 else { return String(preview.games) }
        return "\(preview.games) + playoffs"
    }

    var body: some View {
        let preview = career.advancePreview(to: target)
        let weeks = Array(min(23, career.week + 1)...23)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Advance to").font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text(verbatim: Self.name(target)).font(.system(.title3, design: .serif).bold())
                        .foregroundStyle(Color.accentColor)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
                    ForEach(weeks, id: \.self) { week in cell(week) }
                }
                let quick = quickPicks
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: min(4, max(1, quick.count))), spacing: 6) {
                    ForEach(quick) { pick in
                        Button { target = pick.week } label: {
                            Text(verbatim: pick.title).font(.caption.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(Color.primary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay {
                                    if target == pick.week {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 1.5)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(target == pick.week ? .isSelected : [])
                    }
                }
                DeskCard {
                    VStack(spacing: 0) {
                        DeskFigureLine(label: "Your games played", value: gamesText(preview))
                        Divider()
                        DeskFigureLine(label: "Always stops at", value: stopText(preview), marked: !preview.stops.isEmpty)
                    }
                }
                VStack(spacing: 0) {
                    DeskHeading(title: "Also stop for")
                    option("Starting player injury", \.starterInjury)
                    Divider()
                    option("Incoming trade offer", \.tradeCalls)
                    Divider()
                    option("Scouting time for a pinned player", \.scoutingUpdates)
                }
            }
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 8)
        }
        // On the scroll view only: set on the whole sheet it replaced the bar buttons' own identifiers, so
        // "advance-go" could not be found.
        .accessibilityIdentifier("advance-sheet")
        .background(Color(uiColor: .systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    dismiss()
                    store.advanceCalendar(to: target)
                } label: { DeskBarLabel(title: "Advance to \(Self.name(preview.arrival).lowercased())") }
                    .accessibilityIdentifier("advance-go")
                Button { dismiss() } label: { DeskBarLabel(title: "Cancel", prominent: false, width: 96) }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.bar)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private struct QuickPick: Identifiable {
        let title: String
        let week: Int
        var id: String { title }
    }

    private var quickPicks: [QuickPick] {
        var picks = [QuickPick(title: "Four weeks", week: min(23, career.week + 4))]
        if career.market?.phase == .season, career.week < Career.tradeDeadlineWeek {
            picks.append(QuickPick(title: "Trade deadline", week: Career.tradeDeadlineWeek))
        }
        if career.week < 19 { picks.append(QuickPick(title: "To the playoffs", week: 19)) }
        picks.append(QuickPick(title: "To season review", week: 23))
        return picks
    }

    private func stopText(_ preview: AdvancePreview) -> String {
        guard !preview.stops.isEmpty else { return "Nothing on the way" }
        return preview.stops.map { stop -> String in
            switch stop {
            case .tradeDeadline(let week): return "Trade deadline, week \(week)"
            case .playoffField: return "Playoff field set"
            }
        }.joined(separator: "\n")
    }

    private func cell(_ week: Int) -> some View {
        let chosen = week == target, passed = week < target
        let game = career.schedule.first { $0.week == week && $0.includes(club) }
        let rival = game.map { $0.home == club ? $0.away : $0.home }
        let deadline = career.market?.phase == .season && week == Career.tradeDeadlineWeek
        let note = deadline ? "DEADLINE" : (week <= 18 && game == nil ? "BYE" : "")
        return Button { target = week } label: {
            VStack(spacing: 3) {
                Text(verbatim: Self.mark(week)).font(.system(size: week <= 18 ? 14 : 10, weight: .bold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                if !note.isEmpty {
                    Text(verbatim: note).font(.system(size: 8, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(chosen ? Color.white : (deadline ? RatingTier.elite.ink : Color.secondary))
                } else if let rival {
                    ClubCrest(club: rival).frame(width: 14, height: 14)
                }
            }
            .foregroundStyle(chosen ? Color.white : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(chosen ? Palette.clubGreen : (passed ? Color.accentColor.opacity(0.18) : Color(uiColor: .tertiarySystemFill)),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Advance to \(Self.name(week).lowercased())"))
        .accessibilityValue(Text(verbatim: [deadline ? "trade deadline" : "", week <= 18 && game == nil ? "bye" : "",
                                            rival.map { "against \(career.clubs[$0].name)" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")))
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("advance-week-\(week)")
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
        .font(.subheadline)
        .frame(minHeight: 44)
    }
}
