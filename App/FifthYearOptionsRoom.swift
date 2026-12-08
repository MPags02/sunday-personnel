import SwiftUI

struct FifthYearOptionsRoom: View {
    var body: some View {
        List { FifthYearOptionCards() }
            .navigationTitle("Fifth-year options")
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// One card for each first-round pick whose fifth-year option is due (#496): the price, what it locks in,
/// the room it leaves, his playing time by season, and the decision.
struct FifthYearOptionCards: View {
    @EnvironmentObject private var store: FrontOffice

    var body: some View {
        let options = store.career?.fifthYearOptions ?? []
        if options.isEmpty {
            Section { Text("There are no pending options.").foregroundStyle(.secondary) }
        } else {
            Section {
                Text("A first-round pick's contract can be extended by one fully guaranteed year. The price is set by position and by what he has done: Basic, Playing time (he played most of the snaps), One Pro Bowl or Multiple Pro Bowls. An option you have not decided lapses when the season starts.")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }
            ForEach(options) { option in FifthYearOptionSection(option: option) }
        }
    }
}

private struct FifthYearOptionSection: View {
    @EnvironmentObject private var store: FrontOffice
    @State private var confirmExercise = false
    @State private var confirmDecline = false
    let option: FifthYearOption

    var body: some View {
        let career = store.career
        let club = career?.userClub
        let player = club.flatMap { id in career?.clubs[id].players.first { $0.id == option.id } }
        Section {
            HStack(spacing: 10) {
                if let career, let club, let player {
                    PlayerHeadshot(athlete: player, career: career, affiliation: career.clubs[club].name)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: option.name).font(.system(.title3, design: .serif).weight(.bold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: "\(option.position.rawValue) · Pick \(option.draftSlot) · \(option.tier.rawValue)")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 4)
                if let career, let club, let player {
                    RatingChip(range: career.marketLine(for: player, observer: club).range)
                }
            }
            .accessibilityElement(children: .combine)
            HStack(alignment: .top, spacing: 8) {
                CapFigure(title: "\(option.optionYear) option", value: money(option.salary))
                CapFigure(title: "\(option.optionYear - 1) locks in", value: money(option.fourthYearSalary))
                CapFigure(title: "\(option.optionYear) room after",
                           value: option.roomAfter < 0 ? "Short " + money(-option.roomAfter) : money(option.roomAfter),
                           tint: option.roomAfter < 0 ? Palette.alertOnGreen : nil)
            }
            LabeledContent("Guaranteed now for \(String(option.optionYear - 1))", value: money(option.fourthYearAlreadyGuaranteed))
                .font(.subheadline)
            FigureTable(columns: ["Season", "Snaps", "Share", "Pro Bowl"], rows: option.seasons.map { season in
                [String(season.year), season.snaps.map { String($0) } ?? "–", share(season),
                 season.proBowl.map { $0 ? "Yes" : "No" } ?? "–"]
            })
            .font(.subheadline)
            HStack(spacing: 8) {
                Button("Exercise option") { confirmExercise = true }
                    .buttonStyle(DeskButtonStyle(kind: .primary))
                    .disabled(!option.canExercise || store.busy)
                    .accessibilityIdentifier("fifth-year-exercise-\(option.id)")
                    .alert("Exercise \(option.name)'s option?", isPresented: $confirmExercise) {
                        Button("Guarantee \(money(option.salary)) for \(String(option.optionYear))") { decide(true) }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Both remaining seasons become fully guaranteed.")
                    }
                Button("Decline option") { confirmDecline = true }
                    .buttonStyle(DeskButtonStyle(kind: .warning))
                    .disabled(store.busy)
                    .accessibilityIdentifier("fifth-year-decline-\(option.id)")
                    .alert("Decline \(option.name)'s option?", isPresented: $confirmDecline) {
                        Button("Decline option", role: .destructive) { decide(false) }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Declining adds no guarantee. The deal ends after \(String(option.optionYear - 1)) unless you extend it.")
                    }
            }
        }
    }

    private func share(_ season: RookieOptionSeason) -> String {
        guard let snaps = season.snaps, let plays = season.clubPlays, plays > 0 else { return "–" }
        return "\(100 * snaps / plays)%"
    }

    private func decide(_ exercise: Bool) {
        store.edit { try $0.decideFifthYearOption(for: option.id, exercise: exercise) }
    }
}
