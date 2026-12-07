import Combine
import SwiftUI

private struct MatchupScouting {
    struct Protection {
        let duel: ProtectionDuel
        let blockerName, rusherName: String
    }

    let protection: Protection?
    let outsideMatchup, readOptionNote: String?
    let protectionNote, coverageNote: String
    let extraProtection, opposingPressure: Double
}

private actor MatchupReader {
    func scouting(in game: Career, club: Int, opponent: Int) -> MatchupScouting? {
        guard !Task.isCancelled else { return nil }
        let plan = game.weeklyPlan(for: club, against: opponent)
        guard !Task.isCancelled else { return nil }
        let opposing = game.weeklyPlan(for: opponent, against: club)
        guard !Task.isCancelled else { return nil }

        let protection = plan.protectionMatchup.map { duel in
            MatchupScouting.Protection(duel: duel, blockerName: game.nameWithUnbrokenOverall(duel.blocker, observer: club),
                                       rusherName: game.nameWithUnbrokenOverall(duel.rusher, observer: club))
        }
        let outsideMatchup: String?
        if let wideout = game.clubs[club].depth(at: .wr).first(where: { $0.weeksOut == 0 }),
           let corner = game.clubs[opponent].depth(at: .cb).first(where: { $0.weeksOut == 0 }) {
            outsideMatchup = "\(game.nameWithUnbrokenOverall(wideout, observer: club)) against \(game.nameWithUnbrokenOverall(corner, observer: club))"
        } else {
            outsideMatchup = nil
        }
        return MatchupScouting(protection: protection, outsideMatchup: outsideMatchup, readOptionNote: plan.readOptionNote,
                               protectionNote: plan.protectionNote, coverageNote: opposing.coverageNote,
                               extraProtection: plan.team.plan.baseProtectionShare, opposingPressure: opposing.team.plan.blitzRate ?? 0.25)
    }
}

struct MatchupBrief: View {
    private struct Request: Equatable {
        let career, revision: UUID
        let club, opponent, year, week: Int
    }

    @EnvironmentObject private var store: FrontOffice
    let game: Career
    let club, opponent: Int
    @State private var revision = UUID()
    @State private var reader = MatchupReader()
    @State private var loaded: (request: Request, scouting: MatchupScouting)?

    private static func perGame(_ points: Int, _ standing: TeamStanding) -> String {
        let games = standing.wins + standing.losses + standing.ties
        return games == 0 ? "–" : (Double(points) / Double(games)).formatted(.number.precision(.fractionLength(1)))
    }

    private var selectedGame: Career {
        guard let current = store.career, current.id == game.id, current.year == game.year, current.week == game.week else {
            return game
        }
        return current
    }

    var body: some View {
        let game = selectedGame
        let request = Request(career: game.id, revision: revision, club: club, opponent: opponent, year: game.year, week: game.week)
        List {
            let offense = game.clubs[club]
            let defense = game.clubs[opponent]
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
            if let loaded, loaded.request == request {
                scoutingSections(loaded.scouting, in: game, offense: offense, defense: defense)
            } else {
                ProgressView("Loading matchup scouting…")
            }
        }
        .navigationTitle("Matchup brief")
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            loaded = nil
        }
        .task(id: request) {
            guard loaded?.request != request, let scouting = await reader.scouting(in: game, club: club, opponent: opponent),
                  !Task.isCancelled, revision == request.revision else { return }
            loaded = (request, scouting)
        }
    }

    @ViewBuilder
    private func scoutingSections(_ scouting: MatchupScouting, in game: Career, offense: GameClub, defense: GameClub) -> some View {
        if let protection = scouting.protection {
            let duel = protection.duel
            Section("Protection") {
                LabeledContent("Rush lane", value: duel.lane.rawValue)
                LabeledContent("Blocker", value: protection.blockerName)
                LabeledContent("Rusher", value: protection.rusherName)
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
                    .accessibilityIdentifier("matchup-blocker-file")
            }
        }
        if let outside = scouting.outsideMatchup {
            Section("Outside matchup") {
                Text(outside).font(.headline)
                Text(defense.plan.defense == .quarters ? "The defense often keeps two safeties high. Watch for the receiver to win underneath." :
                        defense.plan.defense == .press ? "Expect isolated releases when the fifth rusher comes." :
                        "The defense changes the picture after the snap. Watch whether the quarterback moves to his outlet.")
            }
        }
        Section("Staff tendencies") {
            LabeledContent("Attack", value: offense.plan.offense.rawValue)
            if let note = scouting.readOptionNote { LabeledContent("Read option", value: note) }
            LabeledContent("Opposing defense", value: defense.plan.defense.rawValue)
            Text(scouting.protectionNote)
            LabeledContent("Planned extra protection", value: scouting.extraProtection.formatted(.percent.precision(.fractionLength(0))))
            Text(scouting.coverageNote)
            LabeledContent("Opponent pressure calls", value: scouting.opposingPressure.formatted(.percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("matchup-opponent-pressure")
        }
    }
}

struct DepthComparison: View {
    let career: Career
    let club: Int
    let position: Position
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var firstID = -1
    @State private var secondID = -1
    @State private var roleIndex = 0
    var body: some View {
        let group = career.clubs[club].depth(at: position)
        let roles = PlayerRole.options(at: position)
        let role = roles[roleIndex]
        List {
            Picker("Football role", selection: $roleIndex) {
                ForEach(roles.indices, id: \.self) { i in Text(roles[i].name).tag(i) }
            }
            Text(role.assignment).font(.subheadline)
            playerMenu("First player", selection: $firstID, group: group)
            playerMenu("Second player", selection: $secondID, group: group)
            ForEach([firstID, secondID].filter { $0 >= 0 }.uniqued(), id: \.self) { id in
                if let p = group.first(where: { $0.id == id }) {
                    let value = career.evaluation(of: p, for: club)
                    Section {
                        Text(career.nameWithOverall(p, observer: club))
                            .font(.title2.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        comparisonRow("Job", value: "\(position.rawValue) \((group.firstIndex(of: p) ?? 0) + 1)")
                        comparisonRow(role.name, value: String(career.staffRoleEstimate(role, for: p, baseline: Int(value.projectedGrade.rounded()), observer: club)))
                        comparisonRow("Age / cap charge", value: "\(p.age) / \(money(career.market?.contracts[id]?.current ?? 0))")
                            .accessibilityIdentifier("comparison-cap-\(id)")
                        Text(value.fit)
                        Text(value.evidence).foregroundStyle(.secondary)
                    }
                }
            }
        }.navigationTitle("Compare \(position.rawValue)s")
            .onAppear {
                firstID = group.first?.id ?? -1
                secondID = group.dropFirst().first?.id ?? firstID
            }
    }

    private func playerMenu(_ title: String, selection: Binding<Int>, group: [Athlete]) -> some View {
        DraftFilterMenu(title, value: group.first { $0.id == selection.wrappedValue }.map { career.nameWithOverall($0, observer: club) } ?? "Unfilled") {
            Picker(title, selection: selection) {
                ForEach(group) { player in Text(career.nameWithOverall(player, observer: club)).tag(player.id) }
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
