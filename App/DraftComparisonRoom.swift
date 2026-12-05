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
        }.navigationTitle(tradePinsOnly ? "Pinned players taken" : "Draft tracker").navigationBarTitleDisplayMode(.inline)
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

struct DraftComparisonRoom: View {
    let career: Career
    let club: Int
    let prospect: Prospect
    @State private var rivalID: Int?

    private var candidates: [Prospect] {
        (career.draft?.board ?? []).filter {
            $0.id != prospect.id && $0.teamID == nil && $0.athlete.position == prospect.athlete.position
        }.sorted { ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id) }
    }

    var body: some View {
        let peers = candidates
        let rank = prospect.publicRank ?? 1
        // A pinned prospect comes first, then the nearest public draft slot.
        let nearby = peers.min {
            if $0.pinned != $1.pinned { return $0.pinned }
            return abs(($0.publicRank ?? rank) - rank) < abs(($1.publicRank ?? rank) - rank)
        }
        let choice = Binding<Int?>(get: { rivalID ?? nearby?.id }, set: { rivalID = $0 })
        List {
            if let rival = peers.first(where: { $0.id == choice.wrappedValue }) {
                Section {
                    Picker("Compare with", selection: choice) {
                        ForEach(peers) { p in
                            Text(career.marketLine(for: p, observer: club).text).tag(Optional(p.id))
                        }
                    }.accessibilityIdentifier("draft-comparator")
                    ForEach([prospect, rival]) { p in
                        let role = p.evaluationRole(in: career.clubs[club].plan)
                        let grade = career.prospectEstimate(for: p, observer: club, role: role)
                        HStack {
                            PlayerHeadshot(athlete: p.athlete, career: career, affiliation: p.school)
                            VStack(alignment: .leading) {
                                MarketLineText(line: career.marketLine(for: p, observer: club))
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
        }.navigationTitle("Compare prospects").navigationBarTitleDisplayMode(.inline)
    }

    private func range(_ rating: ScoutedRating) -> String {
        guard let low = rating.low, let high = rating.high else { return "Unscouted" }
        return "\(low)–\(high)"
    }
}
