import SwiftUI

struct MatchupBrief: View {
    let game: Career
    let club, opponent: Int
    var body: some View {
        List {
            let offense = game.clubs[club]
            let defense = game.clubs[opponent]
            let plan = game.weeklyPlan(for: club, against: opponent)
            let opposing = game.weeklyPlan(for: opponent, against: club)
            if let qb = available(offense, .qb), let tackle = available(offense, .ot), let edge = available(defense, .edge) {
                Section("Protection") {
                    Text("\(tackle.name) against \(edge.name)").font(.headline)
                    let gap = tackle.skills.technique - edge.skills.technique
                    Text(gap < -5 ? "Our staff expects the edge to win early. Long-developing routes leave the quarterback exposed." :
                            gap > 5 ? "Our staff expects the tackle to buy time. The receiver still has to separate before the rush arrives." :
                            "The staff sees an even matchup. Protection help could decide which routes develop.")
                    Text(qb.style.vertical > 0.55 ? "\(qb.name) tends to wait for a downfield window." : "\(qb.name) usually looks for an earlier release.")
                    if let film = game.statistics[tackle.id]?.film {
                        LabeledContent("Pressures allowed", value: "\(film.pressuresAllowed) in \(film.passBlocks) blocks")
                    }
                    NavigationLink("Review \(tackle.name)’s file") { AthleteCard(athlete: tackle, line: game.statistics[tackle.id]) }
                }
            }
            if let wideout = available(offense, .wr), let corner = available(defense, .cb) {
                Section("Outside matchup") {
                    Text("\(wideout.name) against \(corner.name)").font(.headline)
                    Text(defense.plan.defense == .quarters ? "The defense often keeps two safeties high. Watch for the receiver to win underneath." :
                            defense.plan.defense == .press ? "Expect isolated releases when the fifth rusher comes." :
                            "The defense changes the picture after the snap. Watch whether the quarterback moves to his outlet.")
                }
            }
            Section("Staff tendencies") {
                LabeledContent("Attack", value: offense.plan.offense.rawValue)
                LabeledContent("Opposing defense", value: defense.plan.defense.rawValue)
                Text(plan.protectionNote)
                LabeledContent("Planned extra protection", value: (plan.team.plan.extraProtection ?? 0.2).formatted(.percent.precision(.fractionLength(0))))
                Text(opposing.coverageNote)
                LabeledContent("Opponent pressure calls", value: (opposing.team.plan.blitzRate ?? 0.25).formatted(.percent.precision(.fractionLength(0))))
            }
        }.navigationTitle("Matchup brief")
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
                        Text(p.name)
                            .font(.title2.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        comparisonRow("Job", value: "\(position.rawValue) \((group.firstIndex(of: p) ?? 0) + 1)")
                        comparisonRow(role.name, value: String(role.estimate(p, baseline: Int(value.projectedGrade.rounded()))))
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
        DraftFilterMenu(title, value: group.first { $0.id == selection.wrappedValue }?.name ?? "Unfilled") {
            Picker(title, selection: selection) {
                ForEach(group) { player in Text(player.name).tag(player.id) }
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
