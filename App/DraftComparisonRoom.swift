import Combine
import SwiftUI

struct DraftFilterMenu<Choices: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title, value: String
    let choices: Choices

    init(_ title: String, value: String, @ViewBuilder choices: () -> Choices) {
        self.title = title
        self.value = value
        self.choices = choices()
    }

    var body: some View {
        Menu {
            choices
        } label: {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                : AnyLayout(HStackLayout())
            layout {
                Text(title).foregroundStyle(.primary)
                if !typeSize.isAccessibilitySize { Spacer() }
                HStack {
                    Text(value).fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.up.chevron.down").font(.caption).accessibilityHidden(true)
                }.foregroundStyle(Color.secondary)
            }.font(.body)
        }
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

struct DraftTrackerRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    var tradePinsOnly = false
    @State private var allSelections = false

    var body: some View {
        List {
            if let career = store.career, let board = career.draft {
                let remaining = board.remainingPicks(for: club)
                LabeledContent("Our remaining picks", value: remaining.isEmpty ? "None" : remaining.map { "#\($0.slot)" }.joined(separator: ", "))
                if !tradePinsOnly {
                    Picker("Selections", selection: $allSelections) {
                        Text("Our board").tag(false)
                        Text("All selections").tag(true)
                    }.pickerStyle(.segmented)
                }
                let selections = tradePinsOnly ? board.pinsTakenAfterTrade(for: club) : board.selected
                let picks = selections.reversed().filter { allSelections || $0.draftInterest(for: club) != nil }
                if picks.isEmpty {
                    Text(allSelections ? "No selections yet." : "No selections from our board yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(picks) { prospect in
                    if let slot = prospect.draftSlot, let owner = prospect.teamID, career.clubs.indices.contains(owner) {
                        NavigationLink {
                            ProspectCard(club: club, prospectID: prospect.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                MarketLineText(line: career.marketLine(for: prospect, observer: club), job: "#\(slot) · \(prospect.athlete.position.rawValue)")
                                Text([career.clubs[owner].name, prospect.draftInterest(for: club)].compactMap { $0 }.joined(separator: " · "))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.accessibilityIdentifier("selected-prospect-\(prospect.id)")
                    }
                }
            }
        }.navigationTitle(tradePinsOnly ? "Pinned players taken" : "Draft tracker")
    }
}

struct ScoutCoverage: View {
    let visit: ScoutAssignment
    var body: some View {
        ForEach(visit.coverage, id: \.self) { line in
            Text(line).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct DraftComparisonChoices {
    struct Row: Identifiable {
        let prospect: Prospect
        let line: MarketLine
        var id: Int { prospect.id }
    }

    let subject: Row
    let peers: [Row]
    let defaultRivalID: Int?
}

private actor DraftComparisonReader {
    func choices(in career: Career, club: Int, prospectID: Int) -> DraftComparisonChoices? {
        guard !Task.isCancelled, let board = career.draft?.board,
              let prospect = board.first(where: { $0.id == prospectID }) else { return nil }
        let peers = board.filter {
            $0.id != prospect.id && $0.teamID == nil && $0.athlete.position == prospect.athlete.position
        }.sorted { ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id) }
        let rank = prospect.publicRank ?? 1
        // A pinned prospect comes first, then the nearest public draft slot.
        let nearby = peers.min {
            if $0.pinned != $1.pinned { return $0.pinned }
            return abs(($0.publicRank ?? rank) - rank) < abs(($1.publicRank ?? rank) - rank)
        }
        var rows: [DraftComparisonChoices.Row] = []
        rows.reserveCapacity(peers.count)
        for peer in peers {
            guard !Task.isCancelled else { return nil }
            rows.append(.init(prospect: peer, line: career.marketLine(for: peer, observer: club)))
        }
        let subject = DraftComparisonChoices.Row(prospect: prospect, line: career.marketLine(for: prospect, observer: club))
        return DraftComparisonChoices(subject: subject, peers: rows, defaultRivalID: nearby?.id)
    }
}

struct DraftComparisonRoom: View {
    @EnvironmentObject private var store: FrontOffice
    let club, prospectID: Int
    @State private var rivalID: Int?
    @State private var revision = UUID()
    @State private var reader = DraftComparisonReader()
    @State private var loaded: (revision: UUID, choices: DraftComparisonChoices?)?

    var body: some View {
        let request = revision
        Group {
            if let career = store.career, let loaded, loaded.revision == request, let choices = loaded.choices {
                comparison(in: career, choices: choices)
            } else if store.career != nil, loaded?.revision != request {
                ProgressView("Loading prospects…")
            }
        }
        .navigationTitle("Compare prospects")
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            loaded = nil
        }
        .task(id: request) {
            guard loaded?.revision != request, let career = store.career else { return }
            let choices = await reader.choices(in: career, club: club, prospectID: prospectID)
            guard !Task.isCancelled, revision == request else { return }
            loaded = (request, choices)
        }
    }

    private func comparison(in career: Career, choices: DraftComparisonChoices) -> some View {
        let prospect = choices.subject.prospect
        let choice = Binding<Int?>(get: {
            if let rivalID, choices.peers.contains(where: { $0.id == rivalID }) { return rivalID }
            return choices.defaultRivalID
        }, set: { rivalID = $0 })
        return List {
            if let selected = choices.peers.first(where: { $0.id == choice.wrappedValue }) {
                let rival = selected.prospect
                Section {
                    Picker("Compare with", selection: choice) {
                        ForEach(choices.peers) { row in
                            Text(row.line.text).tag(Optional(row.id))
                        }
                    }.accessibilityIdentifier("draft-comparator")
                    ForEach([choices.subject, selected]) { row in
                        let p = row.prospect
                        let role = p.evaluationRole(in: career.clubs[club].plan)
                        let grade = career.prospectEstimate(for: p, observer: club, role: role)
                        HStack {
                            PlayerHeadshot(athlete: p.athlete, career: career, affiliation: p.school)
                            VStack(alignment: .leading) {
                                MarketLineText(line: row.line)
                                Text(p.scoutingBrief(for: role, observer: club).takeaway)
                                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                                Text("\(role.name) · \(grade.confidence)").font(.caption).foregroundStyle(.secondary)
                                    .accessibilityIdentifier("comparison-role-confidence-\(p.id)")
                                Text("\(p.school) · \(p.projectedRound)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                let preferred = PlayerRole.preferred(at: prospect.athlete.position, in: career.clubs[club].plan)
                let firstRole = prospect.visits.last(where: { $0.method == .film })?.roleName ?? prospect.boardRole ?? preferred.name
                ForEach(PlayerRole.options(at: prospect.athlete.position).sorted { $0.name == firstRole && $1.name != firstRole }, id: \.name) { role in
                    Section(role.name + (role.name == preferred.name ? " · Club scheme" : "")) {
                        let first = prospect.visits.first { $0.method == .film && $0.roleName == role.name }?.runTiming?.reads
                        let second = rival.visits.first { $0.method == .film && $0.roleName == role.name }?.runTiming?.reads
                        ForEach(first ?? second ?? []) { read in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(read.label).font(.subheadline.bold())
                                LabeledContent(prospect.athlete.name, value: first?.first { $0.id == read.id }?.value ?? "Uncharted")
                                LabeledContent(rival.athlete.name, value: second?.first { $0.id == read.id }?.value ?? "Uncharted")
                            }
                        }
                        ForEach([prospect, rival]) { p in
                            let estimate = career.prospectEstimate(for: p, observer: club, role: role)
                            VStack(alignment: .leading) {
                                LabeledContent(p.athlete.name, value: "\(estimate.low)–\(estimate.high)")
                                if let tape = p.assignment(for: role) {
                                    Text(tape.inventory).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                let firstRatings = prospect.boardSkillRatings(observer: club)
                let otherRatings = Dictionary(uniqueKeysWithValues: rival.individualRatings(observer: club).map { ($0.id, $0) })
                let pairs = firstRatings.compactMap { first in otherRatings[first.id].map { (first, $0) } }
                Section("Individual ratings") {
                    ForEach(pairs.filter { $0.0.low != nil || $0.1.low != nil }, id: \.0.id) { first, second in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(first.label).font(.headline)
                            LabeledContent(prospect.athlete.name, value: range(first))
                            LabeledContent(rival.athlete.name, value: range(second))
                        }
                    }
                    let unknown = pairs.filter { $0.0.low == nil && $0.1.low == nil }.map { $0.0.label }
                    if !unknown.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Unscouted for both").font(.headline)
                            Text(unknown.joined(separator: ", ")).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func range(_ rating: ScoutedRating) -> String {
        guard let low = rating.low, let high = rating.high else { return "Unscouted" }
        return "\(low)–\(high)"
    }
}
