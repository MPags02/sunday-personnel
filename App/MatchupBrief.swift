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
        }.navigationTitle("Matchup brief").navigationBarTitleDisplayMode(.inline)
    }

    private func available(_ club: GameClub, _ position: Position) -> Athlete? {
        club.depth(at: position).first { $0.weeksOut == 0 }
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
        }.navigationTitle("Compare \(position.rawValue)s").navigationBarTitleDisplayMode(.inline)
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
