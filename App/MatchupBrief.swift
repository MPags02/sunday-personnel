import Combine
import SwiftUI

struct MatchupBrief: View {
    let game: Career
    let club, opponent: Int

    private static func perGame(_ points: Int, _ standing: TeamStanding) -> String {
        let games = standing.wins + standing.losses + standing.ties
        return games == 0 ? "–" : (Double(points) / Double(games)).formatted(.number.precision(.fractionLength(1)))
    }
    var body: some View {
        List {
            let offense = game.clubs[club]
            let defense = game.clubs[opponent]
            let plan = game.weeklyPlan(for: club, against: opponent)
            let opposing = game.weeklyPlan(for: opponent, against: club)
            let table = Standings.table(game.schedule)
            let ours = table[club], theirs = table[opponent]
            // Both clubs side by side (#462) before the written tendencies.
            Section("\(offense.name) against \(defense.name)") {
                FigureTable(columns: ["Season so far", "Yours", "Theirs"], rows: [
                    ["Record", ours.label, theirs.label],
                    ["Points per game", Self.perGame(ours.pointsFor, ours), Self.perGame(theirs.pointsFor, theirs)],
                    ["Allowed per game", Self.perGame(ours.pointsAgainst, ours), Self.perGame(theirs.pointsAgainst, theirs)],
                ])
            }
            if let duel = plan.protectionMatchup {
                Section("Protection") {
                    LabeledContent("Rush lane", value: duel.lane.rawValue)
                    LabeledContent("Blocker", value: game.nameWithUnbrokenOverall(duel.blocker, observer: club))
                    LabeledContent("Rusher", value: game.nameWithUnbrokenOverall(duel.rusher, observer: club))
                    if let line = game.statistics[duel.blocker.id], let headline = line.protectionHeadline {
                        Text(headline).font(.headline)
                        if let film = line.film {
                            LabeledContent("Pressures allowed", value: String(film.pressuresAllowed))
                        }
                    }
                    if let line = game.statistics[duel.rusher.id], let reps = line.film?.rushOpportunities, reps > 0 {
                        LabeledContent("Pass rush", value: "\(line.defensiveSacks.formatted()) sacks · \(line.pressures) pressures")
                    }
                    NavigationLink("Review \(duel.blocker.name)’s file") { AthleteCard(athlete: duel.blocker, line: game.statistics[duel.blocker.id]) }
                }
            }
            if let wideout = available(offense, .wr), let corner = available(defense, .cb) {
                Section("Outside matchup") {
                    Text("\(game.nameWithUnbrokenOverall(wideout, observer: club)) against \(game.nameWithUnbrokenOverall(corner, observer: club))").font(.headline)
                    Text(defense.plan.defense == .quarters ? "The defense often keeps two safeties high. Watch for the receiver to win underneath." :
                            defense.plan.defense == .press ? "Expect isolated releases when the fifth rusher comes." :
                            "The defense changes the picture after the snap. Watch whether the quarterback moves to his outlet.")
                }
            }
            Section("Staff tendencies") {
                LabeledContent("Attack", value: offense.plan.offense.rawValue)
                if let note = plan.readOptionNote { LabeledContent("Read option", value: note) }
                LabeledContent("Opposing defense", value: defense.plan.defense.rawValue)
                Text(plan.protectionNote)
                LabeledContent("Planned extra protection", value: plan.team.plan.baseProtectionShare.formatted(.percent.precision(.fractionLength(0))))
                Text(opposing.coverageNote)
                LabeledContent("Opponent pressure calls", value: (opposing.team.plan.blitzRate ?? 0.25).formatted(.percent.precision(.fractionLength(0))))
            }
        }.navigationTitle("Matchup brief")
    }

    private func available(_ club: GameClub, _ position: Position) -> Athlete? {
        club.depth(at: position).first { $0.weeksOut == 0 }
    }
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
        .navigationTitle("Compare \(position.rawValue)s")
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
