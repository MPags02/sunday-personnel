import SwiftUI

/// How the Team tab shows a club: one position's depth chart, or every player in one sortable table (#454).
enum TeamView: String, CaseIterable {
    case depth = "Depth chart", roster = "Roster"
}

/// The switch between the depth chart and the roster table, as the first row of either list.
struct TeamViewPicker: View {
    @Binding var selection: TeamView

    var body: some View {
        Picker("Team view", selection: $selection) {
            ForEach(TeamView.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        .accessibilityIdentifier("team-view")
    }
}

/// A figure the roster table can sort by.
enum RosterColumn: String, CaseIterable, Identifiable {
    case age, overall, potential, capHit, years

    var id: String { rawValue }

    var short: String {
        switch self {
        case .age: "Age"
        case .overall: "OVR"
        case .potential: "Pot"
        case .capHit: "Cap"
        case .years: "Yrs"
        }
    }

    var title: String {
        switch self {
        case .age: "Age"
        case .overall: "Overall"
        case .potential: "Potential"
        case .capHit: "Cap hit"
        case .years: "Contract years left"
        }
    }

    /// Youngest first reads best for age; every other figure opens highest first.
    var lowerIsBetter: Bool { self == .age }

    var width: CGFloat {
        switch self {
        case .age: 28
        case .overall: 40
        case .potential: 44
        case .capHit: 54
        case .years: 26
        }
    }
}

/// One player's row of figures. The overall and potential are what the GM's club is allowed to see: true
/// ratings for its own roster, the staff's read for anyone else.
struct RosterEntry: Identifiable {
    let athlete: Athlete
    let order: Int
    let job: String
    let line: MarketLine
    let potential: PotentialRead
    let capHit: Int?
    let years: Int?

    var id: Int { athlete.id }

    /// A read such as "63–67" sorts by its middle.
    var overallValue: Double {
        let ends = line.range.split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
        return ends.isEmpty ? 0 : ends.reduce(0, +) / Double(ends.count)
    }

    func value(_ column: RosterColumn) -> Double {
        switch column {
        case .age: Double(athlete.age)
        case .overall: overallValue
        case .potential: Double(potential.high) + Double(potential.low) / 1_000
        case .capHit: Double(capHit ?? -1)
        case .years: Double(years ?? -1)
        }
    }

    func text(_ column: RosterColumn) -> String {
        switch column {
        case .age: String(athlete.age)
        case .overall: line.range
        case .potential: potential.peaked ? "Peak" : potential.text
        case .capHit: capHit.map(money) ?? "–"
        case .years: years.map { $0 == 0 ? "Exp" : String($0) } ?? "–"
        }
    }

    func spoken(_ column: RosterColumn) -> String {
        switch column {
        case .potential: potential.peaked ? "at peak" : potential.text
        case .capHit: capHit.map(money) ?? "no contract"
        case .years: years.map { $0 == 0 ? "expiring" : String($0) } ?? "no contract"
        default: text(column)
        }
    }
}

/// Every player on a club with age, overall, potential, cap hit and contract years in columns. Tapping a
/// heading sorts by it; tapping it again reverses the order. "Player" returns to depth chart order.
struct RosterTable: View {
    let career: Career
    let club: Int
    let editable: Bool
    @Binding var view: TeamView
    @State private var sort: RosterColumn?
    @State private var ascending = false
    @State private var filter: Position?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var showsTable: Bool { typeSize < .xxLarge }

    private var entries: [RosterEntry] {
        let team = career.clubs[club]
        let observer = career.userClub ?? club
        let market = career.market
        var order = 0
        var rows: [RosterEntry] = []
        for position in Position.allCases where filter == nil || filter == position {
            for (rank, player) in team.depth(at: position).enumerated() {
                let deal = market?.contracts[player.id]
                let expiring = market?.rights[player.id] == club
                rows.append(RosterEntry(athlete: player, order: order, job: "\(position.rawValue)\(rank + 1)",
                                        line: career.marketLine(for: player, observer: observer),
                                        potential: career.potentialRead(of: player, observer: observer),
                                        capHit: deal?.current, years: deal.map { expiring ? 0 : $0.years }))
                order += 1
            }
        }
        guard let sort else { return rows }
        return rows.sorted { a, b in
            let x = a.value(sort), y = b.value(sort)
            if x == y { return a.order < b.order }
            return ascending ? x < y : x > y
        }
    }

    var body: some View {
        let rows = entries
        List {
            Section {
                TeamViewPicker(selection: $view)
                Picker("Position", selection: $filter) {
                    Text("All positions").tag(Optional<Position>.none)
                    ForEach(Position.allCases) { Text($0.rawValue).tag(Optional($0)) }
                }
                .accessibilityIdentifier("roster-position")
                if !showsTable {
                    Picker("Sort by", selection: Binding(get: { sort }, set: { sort = $0; ascending = $0?.lowerIsBetter ?? false })) {
                        Text("Depth chart order").tag(Optional<RosterColumn>.none)
                        ForEach(RosterColumn.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                }
            }
            Section {
                ForEach(rows) { entry in
                    NavigationLink {
                        AthleteCard(athlete: entry.athlete, line: career.statistics[entry.id], depthClub: editable ? club : nil,
                                    siblings: rows.map(\.athlete))
                    } label: {
                        RosterRow(entry: entry, sort: sort, showsTable: showsTable, career: career, affiliation: career.clubs[club].name)
                    }
                    .accessibilityIdentifier("roster-\(entry.id)")
                }
            } header: {
                if showsTable { RosterHeader(sort: $sort, ascending: $ascending) }
            } footer: {
                footer(rows)
            }
        }
        .listStyle(.plain)
    }

    @ViewBuilder private func footer(_ rows: [RosterEntry]) -> some View {
        let count = "\(rows.count) \(rows.count == 1 ? "player" : "players")"
        let total = rows.compactMap(\.capHit).reduce(0, +)
        let read = career.userClub == club ? "" : " Overall and potential are your staff's read."
        VStack(alignment: .leading, spacing: 2) {
            Text("\(count) · \(money(total)) cap hit this season.\(read)")
            if showsTable { Text("Tap a column to sort; tap it again to reverse.") }
        }
    }
}

private struct RosterHeader: View {
    @Binding var sort: RosterColumn?
    @Binding var ascending: Bool
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    var body: some View {
        HStack(spacing: 4) {
            Button {
                sort = nil
                ascending = false
            } label: {
                Text("Player").frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(sort == nil ? Color.primary : Color.secondary)
            .fontWeight(sort == nil ? .bold : .regular)
            .accessibilityLabel(Text("Sort by depth chart order"))
            .accessibilityAddTraits(sort == nil ? .isSelected : [])
            .accessibilityIdentifier("roster-sort-order")
            ForEach(RosterColumn.allCases) { column in
                let sorted = column == sort
                Button {
                    if sorted { ascending.toggle() }
                    else {
                        ascending = column.lowerIsBetter
                        sort = column
                    }
                } label: {
                    HStack(spacing: 1) {
                        Text(column.short).lineLimit(1).minimumScaleFactor(0.7)
                        if sorted {
                            Image(systemName: ascending ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                        }
                    }
                    .frame(width: column.width * scale, alignment: .trailing)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(sorted ? Color.primary : Color.secondary)
                .fontWeight(sorted ? .bold : .regular)
                .accessibilityLabel(Text("Sort by \(column.title)"))
                .accessibilityValue(Text(sorted ? (ascending ? "Sorted lowest first" : "Sorted highest first") : ""))
                .accessibilityAddTraits(sorted ? .isSelected : [])
                .accessibilityIdentifier("roster-sort-\(column.rawValue)")
            }
        }
        .font(.caption)
        .textCase(nil)
        .padding(.trailing, 18) // Lines the headings up over the figures, clear of the rows' chevrons.
    }
}

private struct RosterRow: View {
    let entry: RosterEntry
    let sort: RosterColumn?
    let showsTable: Bool
    let career: Career
    let affiliation: String
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1

    var body: some View {
        let injured = entry.athlete.weeksOut > 0
        let status = injured ? "\(entry.job) · Out \(entry.athlete.weeksOut) wk" : entry.job
        Group {
            if showsTable {
                HStack(spacing: 4) {
                    PlayerHeadshot(athlete: entry.athlete, career: career, affiliation: affiliation).padding(.trailing, 2)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: entry.athlete.name).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.75)
                        HStack(spacing: 3) {
                            // An icon marks the injury, so color is not the only signal.
                            if injured { Image(systemName: "cross.case.fill").accessibilityHidden(true) }
                            Text(verbatim: status).lineLimit(1)
                        }
                        .font(.caption2.weight(injured ? .semibold : .regular))
                        .foregroundStyle(injured ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(RosterColumn.allCases) { column in
                        Group {
                            // The overall wears its tier's color, as it does on the depth chart (#485).
                            if column == .overall { RatingTag(range: entry.line.range) }
                            else {
                                Text(verbatim: entry.text(column))
                                    .font(.caption.weight(column == sort ? .bold : .regular)).monospacedDigit()
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                        }
                        .frame(width: column.width * scale, alignment: .trailing)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: entry.athlete.name).font(.headline).foregroundStyle(Color.primary)
                    Text(verbatim: status).font(.subheadline).foregroundStyle(Color.secondary)
                    Text(verbatim: RosterColumn.allCases.map { "\($0.short) \(entry.text($0))" }.joined(separator: "\u{00A0}· "))
                        .font(.subheadline).foregroundStyle(Color.primary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(entry.job) \(entry.athlete.name)" + (injured ? ", out \(entry.athlete.weeksOut) weeks" : "")))
        .accessibilityValue(Text(verbatim: RosterColumn.allCases.map { "\($0.title) \(entry.spoken($0))" }.joined(separator: ", ")))
    }
}
