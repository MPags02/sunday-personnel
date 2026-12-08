import SwiftUI

/// The weekly matchup brief. The screen itself is MatchupDesk (#495).
struct MatchupBrief: View {
    let game: Career
    let club, opponent: Int

    var body: some View { MatchupDesk(game: game, club: club, opponent: opponent) }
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
                            .opensPlayerFile(.athlete(p))
                        comparisonRow("Job", value: "\(position.rawValue) \((group.firstIndex(of: p) ?? 0) + 1)")
                        comparisonRow(role.name, value: String(career.staffRoleEstimate(role, for: p, baseline: Int(value.projectedGrade.rounded()), observer: club)))
                        comparisonRow("Age / cap charge", value: "\(p.age) / \(money(career.market?.contracts[id]?.current ?? 0))")
                            .accessibilityIdentifier("comparison-cap-\(id)")
                        Text(value.fit)
                        Text(value.evidence).foregroundStyle(.secondary)
                    }
                }
            }
        }.navigationTitle("Compare \(position.rawValue)s").playerFiles()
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
