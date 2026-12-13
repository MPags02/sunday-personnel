import Combine
import SwiftUI

/// The weekly matchup brief. The screen itself is MatchupDesk (#495).
struct MatchupBrief: View {
    let game: Career
    let club, opponent: Int

    var body: some View { MatchupDesk(game: game, club: club, opponent: opponent) }
}

private struct DepthComparisonPlayer: Identifiable {
    let athlete: Athlete
    let title: String
    let rank: Int

    var id: Int { athlete.id }
}

private struct DepthComparisonCard {
    let roleGrades: [Int]
    let ageAndCap: String
    let fit, evidence: String
}

private actor DepthComparisonReader {
    func players(in career: Career, club: Int, position: Position) -> [DepthComparisonPlayer]? {
        let observer = career.userClub ?? club
        var players: [DepthComparisonPlayer] = []
        for (index, athlete) in career.clubs[club].depth(at: position).enumerated() {
            guard !Task.isCancelled else { return nil }
            players.append(.init(athlete: athlete, title: career.nameWithOverall(athlete, observer: observer), rank: index + 1))
        }
        return players
    }

    func cards(for players: [DepthComparisonPlayer], in career: Career, club: Int, position: Position) -> [Int: DepthComparisonCard]? {
        let observer = career.userClub ?? club
        let roles = PlayerRole.options(at: position)
        var cards: [Int: DepthComparisonCard] = [:]
        for player in players {
            guard !Task.isCancelled else { return nil }
            let athlete = player.athlete
            let value = career.evaluation(of: athlete, for: observer)
            let baseline = Int(value.projectedGrade.rounded())
            let skills = career.staffSkills(of: athlete, for: observer)
            let grades = roles.map { $0.estimate(athlete, baseline: baseline, read: skills) }
            let cap = career.market?.contracts[athlete.id]?.current ?? 0
            cards[player.id] = .init(roleGrades: grades, ageAndCap: "\(athlete.age) / \(money(cap))",
                                     fit: value.fit, evidence: value.evidence)
        }
        return cards
    }
}

struct DepthComparison: View {
    private struct Request: Equatable {
        let revision: UUID
        let club: Int
        let position: Position
    }

    private struct Snapshot {
        let request: Request
        let players: [DepthComparisonPlayer]
        var cards: [Int: DepthComparisonCard] = [:]
    }

    @EnvironmentObject private var store: FrontOffice
    @Environment(\.dynamicTypeSize) private var typeSize
    let career: Career
    let club: Int
    let position: Position
    @State private var firstID: Int?
    @State private var secondID: Int?
    @State private var roleIndex = 0
    @State private var revision = UUID()
    @State private var snapshot: Snapshot?
    @State private var reader = DepthComparisonReader()

    var body: some View {
        let request = Request(revision: revision, club: club, position: position)
        Group {
            if let snapshot, snapshot.request == request {
                comparison(snapshot)
            } else {
                ProgressView("Loading players…")
            }
        }
        .navigationTitle("Compare \(position.rawValue)s").playerFiles()
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            snapshot = nil
        }
        .task(id: request) {
            guard snapshot?.request != request, let current = store.career, current.id == career.id,
                  let players = await reader.players(in: current, club: club, position: position),
                  !Task.isCancelled, revision == request.revision else { return }
            if !players.contains(where: { $0.id == firstID }) {
                firstID = players.first?.id
            }
            if !players.contains(where: { $0.id == secondID }) {
                secondID = players.dropFirst().first?.id ?? firstID
            }
            snapshot = Snapshot(request: request, players: players)
        }
    }

    private func comparison(_ prepared: Snapshot) -> some View {
        let roles = PlayerRole.options(at: position)
        let role = roles[roleIndex]
        let selected = [firstID, secondID].compactMap { $0 }.uniqued()
        return List {
            DraftFilterMenu("Football role", value: role.name) {
                Picker("Football role", selection: $roleIndex) {
                    ForEach(roles.indices, id: \.self) { i in Text(roles[i].name).tag(i) }
                }.pickerStyle(.inline)
            }
            .accessibilityIdentifier("depth-role-picker")
            Text(role.assignment).font(.subheadline)
            playerMenu("First player", selection: $firstID, players: prepared.players)
            playerMenu("Second player", selection: $secondID, players: prepared.players)
            ForEach(selected, id: \.self) { id in
                if let player = prepared.players.first(where: { $0.id == id }) {
                    Section {
                        Text(player.title)
                            .font(.title2.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .opensPlayerFile(.athlete(player.athlete))
                        if let card = prepared.cards[id] {
                            comparisonRow("Job", value: "\(position.rawValue) \(player.rank)")
                            comparisonRow(role.name, value: String(card.roleGrades[roleIndex]))
                                .accessibilityIdentifier("comparison-role-\(id)")
                            comparisonRow("Age / cap charge", value: card.ageAndCap)
                                .accessibilityIdentifier("comparison-cap-\(id)")
                            Text(card.fit)
                            Text(card.evidence).foregroundStyle(.secondary)
                        } else {
                            ProgressView("Loading player comparison…")
                        }
                    }
                }
            }
        }
        .task(id: selected) {
            let missing = selected.compactMap { id in
                prepared.cards[id] == nil ? prepared.players.first(where: { $0.id == id }) : nil
            }
            guard !missing.isEmpty, let current = store.career, current.id == career.id,
                  let cards = await reader.cards(for: missing, in: current, club: club, position: position),
                  !Task.isCancelled, snapshot?.request == prepared.request else { return }
            snapshot?.cards.merge(cards) { existing, _ in existing }
        }
    }

    private func playerMenu(_ title: String, selection: Binding<Int?>, players: [DepthComparisonPlayer]) -> some View {
        DraftFilterMenu(title, value: players.first { $0.id == selection.wrappedValue }?.title ?? "Unfilled") {
            Picker(title, selection: selection) {
                ForEach(players) { player in Text(player.title).tag(Optional(player.id)) }
            }.pickerStyle(.inline)
        }
    }

    private func comparisonRow(_ title: String, value: String) -> some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        return layout {
            Text(title)
            if !stacked { Spacer() }
            Text(value).foregroundStyle(.secondary)
        }
        .font(.body)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
