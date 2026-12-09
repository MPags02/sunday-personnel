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

/// The draft as it stands (#529): where the clock is and what the club still holds on a green card, then the
/// selections as one table. On the clock, a third view lists the clubs to call about the pick.
struct DraftTrackerRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    var tradePinsOnly = false
    @State private var view = 0

    var body: some View {
        List {
            if let career = store.career, let board = career.draft {
                let remaining = board.remainingPicks(for: club)
                let ours = board.onClock.flatMap { $0.owner == club ? $0 : nil }
                Section {
                    MoveFigures(items: [
                        (label: "On the clock", value: board.onClock == nil ? "Done" : "#\(board.cursor + 1)"),
                        (label: "Our next", value: remaining.first.map { "#\($0.slot)" } ?? "None"),
                        (label: "Picks left", value: String(remaining.count)),
                        (label: "Taken", value: String(board.selected.count)),
                    ])
                    SheetFact(label: "Our remaining picks",
                              value: remaining.isEmpty ? "None" : remaining.map { "#\($0.slot)" }.joined(separator: ", "))
                    if !tradePinsOnly {
                        Picker("Selections", selection: $view) {
                            Text("Our board").tag(0)
                            Text("All selections").tag(1)
                            if ours != nil { Text("Trade pick").tag(2) }
                        }.pickerStyle(.segmented)
                    }
                }
                if view == 2, !tradePinsOnly, let ours {
                    DraftPartnerRows(pick: ours, game: career, board: board)
                } else {
                    let all = view == 1
                    let selections = tradePinsOnly ? board.pinsTakenAfterTrade(for: club) : board.selected
                    let picks = selections.reversed().filter { all || $0.draftInterest(for: club) != nil }
                    Section {
                        if picks.isEmpty {
                            Text(all ? "No selections yet." : "No selections from our board yet.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(picks) { prospect in
                            if prospect.draftSlot != nil, let owner = prospect.teamID, career.clubs.indices.contains(owner) {
                                NavigationLink {
                                    ProspectCard(club: club, prospectID: prospect.id)
                                } label: {
                                    DraftSelectionRow(prospect: prospect, career: career, club: club)
                                }
                                .accessibilityLabel(Text(verbatim: DraftSelectionRow.spokenLine(prospect, career: career, club: club)))
                                .accessibilityIdentifier("selected-prospect-\(prospect.id)")
                            }
                        }
                    }
                }
            }
        }.navigationTitle(tradePinsOnly ? "Pinned players taken" : "Draft tracker")
    }
}

/// The clubs to call about a pick as a table: crest, club, and where each picks next.
struct DraftPartnerRows: View {
    let pick: PickRight
    let game: Career
    let board: DraftOffice

    var body: some View {
        Section {
            HStack(spacing: 8) {
                Text(verbatim: "Club").frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "Their next pick")
            }
            .font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
            .padding(.trailing, 16)
            .accessibilityHidden(true)
            ForEach(board.tradePartners(for: pick.owner, among: game.clubs)) { partner in
                NavigationLink {
                    TradeDesk(club: pick.owner, partner: partner.id, offering: pick)
                } label: {
                    HStack(spacing: 8) {
                        ClubCrest(club: partner.id).frame(width: 22, height: 22).accessibilityHidden(true)
                        Text(verbatim: partner.club.name).font(.system(.body, design: .serif))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: partner.nextPickLabel).font(.subheadline).monospacedDigit()
                            .foregroundStyle(Color.secondary)
                    }
                }
                .accessibilityLabel(Text(verbatim: "\(partner.club.name), \(partner.nextPickLabel)"))
                .accessibilityIdentifier("draft-partner-\(partner.id)")
            }
        } header: {
            Text(verbatim: "Offering \(game.pickLabel(pick))")
        } footer: {
            Text("Pick a club to open the trade table with this pick on your side.")
        }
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

/// Two prospects side by side (#529): both on one green card, then either the staff's read of each in every
/// role or their individual ratings as one two-column table with the better side marked.
struct DraftComparisonRoom: View {
    private enum Topic: String, CaseIterable, Identifiable {
        case roles = "By role", ratings = "Ratings"
        var id: Self { self }
    }

    @State private var topic = Topic.roles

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
        .navigationTitle("Compare prospects").playerFiles()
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
                    HStack(alignment: .top, spacing: 12) {
                        side(choices.subject, in: career)
                        side(selected, in: career)
                    }
                    .padding(.vertical, 6)
                    .environment(\.colorScheme, .dark)
                    .listRowBackground(Palette.clubGreen)
                    Picker("Compare with", selection: choice) {
                        ForEach(choices.peers) { row in
                            Text(row.line.text).tag(Optional(row.id))
                        }
                    }.accessibilityIdentifier("draft-comparator")
                    Picker("Compare", selection: $topic) {
                        ForEach(Topic.allCases) { Text(verbatim: $0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("comparison-topic")
                }
                switch topic {
                case .roles: roles(against: rival, prospect: prospect, career: career)
                case .ratings: ratings(against: rival, prospect: prospect)
                }
            }
        }
    }

    private func short(_ p: Prospect) -> String {
        p.athlete.name.split(separator: " ").last.map(String.init) ?? p.athlete.name
    }

    /// One prospect's half of the green card: face, name, school and round, the staff read and how sure it is.
    private func side(_ row: DraftComparisonChoices.Row, in career: Career) -> some View {
        let p = row.prospect
        let role = p.evaluationRole(in: career.clubs[club].plan)
        let grade = career.prospectEstimate(for: p, observer: club, role: role)
        let line = row.line
        return VStack(spacing: 4) {
            PlayerHeadshot(athlete: p.athlete, career: career, affiliation: p.school)
                .accessibilityHidden(true)
            Text(verbatim: p.athlete.name).font(.system(.subheadline, design: .serif).weight(.semibold))
                .foregroundStyle(Color.white).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.75)
            Text(verbatim: "\(p.school) · \(p.projectedRound)").font(.caption).foregroundStyle(Palette.mist)
                .multilineTextAlignment(.center).lineLimit(2)
            RatingChip(range: line.range)
                .accessibilityLabel(Text(verbatim: "Staff read \(line.range)"))
            Text(verbatim: "\(role.name) · \(grade.confidence)").font(.caption).foregroundStyle(Palette.mist)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("comparison-role-confidence-\(p.id)")
        }
        .frame(maxWidth: .infinity)
    }

    /// A film read is a sentence, so each prospect's reads under the measure they answer, one line each.
    private func reading(_ p: Prospect, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: short(p)).font(.subheadline).foregroundStyle(Color.secondary)
            Spacer(minLength: 8)
            Text(verbatim: value).font(.subheadline.weight(.semibold)).multilineTextAlignment(.trailing)
        }
    }

    private func leader(_ first: (Int, Int)?, _ second: (Int, Int)?) -> Int? {
        guard let first, let second else { return nil }
        let a = first.0 + first.1, b = second.0 + second.1
        return a == b ? nil : (a > b ? 0 : 1)
    }

    @ViewBuilder private func roles(against rival: Prospect, prospect: Prospect, career: Career) -> some View {
        let preferred = PlayerRole.preferred(at: prospect.athlete.position, in: career.clubs[club].plan)
        let firstRole = prospect.visits.last(where: { $0.method == .film })?.roleName ?? prospect.boardRole ?? preferred.name
        ForEach(PlayerRole.options(at: prospect.athlete.position).sorted { $0.name == firstRole && $1.name != firstRole }, id: \.name) { role in
            Section {
                let first = prospect.visits.first { $0.method == .film && $0.roleName == role.name }?.runTiming?.reads
                let second = rival.visits.first { $0.method == .film && $0.roleName == role.name }?.runTiming?.reads
                ForEach(first ?? second ?? []) { read in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(read.label).font(.subheadline.bold())
                        reading(prospect, first?.first { $0.id == read.id }?.value ?? "Uncharted")
                        reading(rival, second?.first { $0.id == read.id }?.value ?? "Uncharted")
                    }
                }
                let mine = career.prospectEstimate(for: prospect, observer: club, role: role)
                let his = career.prospectEstimate(for: rival, observer: club, role: role)
                PairHeader(title: "Staff read", first: short(prospect), second: short(rival))
                PairRow(label: "Overall in this role", firstName: prospect.athlete.name, secondName: rival.athlete.name,
                        first: "\(mine.low)–\(mine.high)", second: "\(his.low)–\(his.high)",
                        leader: leader((mine.low, mine.high), (his.low, his.high)))
                ForEach([prospect, rival]) { p in
                    if let tape = p.assignment(for: role) {
                        Text(verbatim: "\(short(p)): \(tape.inventory)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                HStack(spacing: 6) {
                    Text(verbatim: role.name)
                    if role.name == preferred.name { SheetTag(text: "Club scheme", tone: .good) }
                }
            }
        }
        Section("Scouts' takeaway") {
            ForEach([prospect, rival]) { p in
                SheetNote(tag: short(p), tone: .info,
                          text: p.scoutingBrief(for: p.evaluationRole(in: career.clubs[club].plan), observer: club).takeaway)
            }
        }
        if prospect.athlete.position == .qb {
            Section {
                NavigationLink("Project in our offense") {
                    QuarterbackFitRoom(career: career, club: club, prospect: prospect)
                }
            }
        }
    }

    @ViewBuilder private func ratings(against rival: Prospect, prospect: Prospect) -> some View {
        let firstRatings = prospect.displayedSkillRatings(observer: club)
        let otherRatings = Dictionary(uniqueKeysWithValues: rival.displayedSkillRatings(observer: club).map { ($0.id, $0) })
        let pairs = firstRatings.compactMap { first in otherRatings[first.id].map { (first, $0) } }
        Section {
            PairHeader(title: "Skill", first: short(prospect), second: short(rival))
            ForEach(pairs.filter { $0.0.low != nil || $0.1.low != nil }, id: \.0.id) { first, second in
                PairRow(label: first.label, firstName: prospect.athlete.name, secondName: rival.athlete.name,
                        first: range(first), second: range(second), leader: leader(bounds(first), bounds(second)))
            }
            let unknown = pairs.filter { $0.0.low == nil && $0.1.low == nil }.map { $0.0.label }
            if !unknown.isEmpty {
                SheetNote(tag: "Unscouted for both", text: unknown.joined(separator: ", "))
            }
        } header: {
            Text("Individual ratings")
        } footer: {
            Text("Public tape ranges are available to every club. Scouting gives you your staff's own ranges. The better side of a row is marked.")
        }
    }

    private func bounds(_ rating: ScoutedRating) -> (Int, Int)? {
        guard let low = rating.low, let high = rating.high else { return nil }
        return (low, high)
    }

    private func range(_ rating: ScoutedRating) -> String {
        guard let low = rating.low, let high = rating.high else { return "Unscouted" }
        return rating.publicTape == true ? "\(low)–\(high) · public tape" : "\(low)–\(high)"
    }
}
