import Combine
import SwiftUI

private extension LeagueHistoryReader {
    func fifthYearQuotes(in career: Career) -> [FifthYearOption]? {
        guard !Task.isCancelled else { return nil }
        let options = career.fifthYearOptions
        return Task.isCancelled ? nil : options
    }
}

struct WithFifthYearOptions<Content: View>: View {
    private struct Request: Equatable {
        let career: UUID
        let revision: UUID
    }

    @EnvironmentObject private var store: FrontOffice
    @State private var revision = UUID()
    @State private var loaded: (request: Request, options: [FifthYearOption])?
    let visible: Bool
    @ViewBuilder let content: ([FifthYearOption]?) -> Content

    var body: some View {
        let career = store.career
        let request = visible && career?.hasFifthYearOptions == true
            ? career.map { Request(career: $0.id, revision: revision) }
            : nil
        let options: [FifthYearOption]? = request == nil
            ? [] : loaded.flatMap { $0.request == request ? $0.options : nil }

        content(options)
            .onReceive(store.$career.dropFirst()) { _ in
                revision = UUID()
                loaded = nil
            }
            .task(id: request) {
                guard let career, let request, options == nil,
                      let quotes = await LeagueHistoryReader.shared.fifthYearQuotes(in: career),
                      !Task.isCancelled, store.career?.id == request.career,
                      revision == request.revision else { return }
                loaded = (request, quotes)
            }
    }
}

struct FifthYearOptionsRoom: View {
    var body: some View {
        WithFifthYearOptions(visible: true) { options in
            List { FifthYearOptionCards(options: options) }
                .navigationTitle("Fifth-year options")
                .navigationBarTitleDisplayMode(.inline)
                .playerFiles()
        }
    }
}

/// One card for each first-round pick whose fifth-year option is due (#496): the price, what it locks in,
/// the room it leaves, his playing time by season, and the decision.
struct FifthYearOptionCards: View {
    let options: [FifthYearOption]?

    var body: some View {
        Section {
            Text("A first-round pick's contract can be extended by one fully guaranteed year. The price is set by position and by what he has done: Basic, Playing time (he played most of the snaps), One Pro Bowl or Multiple Pro Bowls. An option you have not decided lapses when the season starts.")
                .font(.footnote).foregroundStyle(Color.secondary)
        }
        if let options {
            if options.isEmpty {
                Section { Text("There are no pending options.").foregroundStyle(.secondary) }
            } else {
                ForEach(options) { option in FifthYearOptionSection(option: option) }
            }
        } else {
            Section { ProgressView("Preparing fifth-year options…") }
        }
    }
}

private struct FifthYearOptionSection: View {
    @EnvironmentObject private var store: FrontOffice
    @State private var pending: MoveConfirmation?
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
                        .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: "\(option.position.rawValue) · Pick \(option.draftSlot) · \(option.tier.rawValue)")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 4)
                if let career, let club, let player {
                    RatingChip(range: career.marketLine(for: player, observer: club).range)
                }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .opensPlayerFile(player.map { PlayerFileTarget.athlete($0) })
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
                Button("Exercise option") {
                    pending = MoveConfirmation(
                        title: "Exercise option",
                        summary: "You pick up \(option.name)'s fifth-year option. Both remaining seasons become fully guaranteed.",
                        figures: [(label: "\(String(option.optionYear)) salary, guaranteed", value: money(option.salary))],
                        confirm: "Guarantee \(money(option.salary)) for \(String(option.optionYear))"
                    ) { decide(true) }
                }
                    .buttonStyle(DeskButtonStyle(kind: .primary))
                    .disabled(!option.canExercise || store.busy)
                    .accessibilityIdentifier("fifth-year-exercise-\(option.id)")
                    .confirmsMove($pending)
                Button("Decline option") {
                    pending = MoveConfirmation(
                        title: "Decline option",
                        summary: "You decline \(option.name)'s fifth-year option. Declining adds no guarantee. The deal ends after \(String(option.optionYear - 1)) unless you extend it.",
                        confirm: "Decline option", keep: "Keep deciding", destructive: true
                    ) { decide(false) }
                }
                    .buttonStyle(DeskButtonStyle(kind: .warning))
                    .disabled(store.busy)
                    .accessibilityIdentifier("fifth-year-decline-\(option.id)")
            }
        }
    }

    private func share(_ season: RookieOptionSeason) -> String {
        guard let snaps = season.snaps, let plays = season.clubPlays, plays > 0 else { return "–" }
        return "\(100 * snaps / plays)%"
    }

    private func decide(_ exercise: Bool) {
        store.edit(done: exercise ? "Option exercised for \(option.name)" : "Option declined for \(option.name)") {
            try $0.decideFifthYearOption(for: option.id, exercise: exercise)
        }
    }
}
