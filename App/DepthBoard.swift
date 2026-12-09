import SwiftUI

/// The three groups the depth chart shows one at a time, so a whole group's positions fit across the screen (#485).
enum DepthUnit: String, CaseIterable, Identifiable {
    case offense = "Offense", defense = "Defense", special = "Special teams"

    var id: Self { self }

    var positions: [Position] {
        switch self {
        case .offense: [.qb, .rb, .wr, .te, .ot, .og, .c]
        case .defense: [.edge, .dt, .lb, .cb, .s]
        case .special: [.k, .p]
        }
    }

    init(holding position: Position) {
        self = DepthUnit.allCases.first { $0.positions.contains(position) } ?? .offense
    }
}

/// What the columns beside each player on the depth chart show.
enum DepthColumns: String, CaseIterable, Identifiable {
    case figures = "Figures", skills = "Skills"

    var id: Self { self }

    static let figureHeads = ["OVR", "Pot", "Cap"]
    static let figureWidths: [CGFloat] = [50, 48, 64]
    static let skillWidth: CGFloat = 31

    /// A short column heading for a rating. The section's footer spells each one out.
    static func short(_ label: String) -> String {
        switch label {
        case "Arm strength": "ARM"
        case "Ball placement", "Placement": "ACC"
        case "Coverage processing", "Coverage reads": "READ"
        case "Mobility": "MOB"
        case "Speed", "Movement speed", "Closing speed": "SPD"
        case "Catching": "CTH"
        case "Route running": "RTE"
        case "Strength", "Play strength": "STR"
        case "Technique", "Running technique", "Hand technique": "TEC"
        case "Awareness": "AWR"
        case "Vision": "VIS"
        case "Power": "PWR"
        case "Ball handling": "BALL"
        case "Anchor strength": "ANC"
        case "Pressure recognition", "Play recognition": "REC"
        case "Rush technique": "RUSH"
        case "Coverage technique": "COV"
        case "Leg strength": "LEG"
        case "Stamina": "STA"
        default: String(label.prefix(3)).uppercased()
        }
    }
}

extension Position {
    /// The position spelled out, for a heading.
    var depthTitle: String {
        switch self {
        case .qb: "Quarterback"
        case .rb: "Running back"
        case .wr: "Wide receiver"
        case .te: "Tight end"
        case .ot: "Offensive tackle"
        case .og: "Guard"
        case .c: "Center"
        case .edge: "Edge rusher"
        case .dt: "Defensive tackle"
        case .lb: "Linebacker"
        case .cb: "Cornerback"
        case .s: "Safety"
        case .k: "Kicker"
        case .p: "Punter"
        }
    }

    /// The position's players in a sentence: "quarterbacks", "safeties".
    var depthPlural: String {
        self == .s ? "safeties" : depthTitle.lowercased() + "s"
    }
}

extension Athlete {
    /// "D. Whitlock": the name a narrow table column can hold.
    var shortName: String {
        let parts = name.split(separator: " ")
        guard parts.count > 1, let initial = parts.first?.first else { return name }
        return "\(initial). \(parts.dropFirst().joined(separator: " "))"
    }

    var lastName: String {
        let parts = name.split(separator: " ")
        return parts.count > 1 ? parts.dropFirst().joined(separator: " ") : name
    }
}

/// A club's overall for a player in a tight space: the same colors and dashed outline as `RatingChip`, smaller.
struct RatingTag: View {
    let range: String

    var body: some View {
        let tier = Int(range).map(RatingTier.init(overall:))
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Text(verbatim: range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))
            .font(.caption.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(tier?.ink ?? Color.primary)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background {
                if let tier { shape.fill(tier.fill) }
                else { shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
            }
    }
}

/// Offense, Defense or Special teams, as three pills.
struct DepthUnitPicker: View {
    @Binding var selection: DepthUnit

    var body: some View {
        HStack(spacing: 6) {
            ForEach(DepthUnit.allCases) { unit in
                let selected = unit == selection
                Button { selection = unit } label: {
                    Text(unit.rawValue).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .foregroundStyle(selected ? Palette.prominentLabel : Color.primary)
                        .background {
                            if selected { Capsule().fill(Color("PitchAccent")) }
                            else { Capsule().strokeBorder(Color(uiColor: .separator)) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("depth-unit-\(unit.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 4, trailing: 12))
        .listRowSeparator(.hidden)
    }
}

/// One card for each position in a unit: the starter's face, overall and name, and how deep the position is.
/// Tapping a card opens that position below. The whole unit fits across the screen, so nothing hides off its edge.
struct PositionRail: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let career: Career
    let club: Int
    let positions: [Position]
    @Binding var selection: Position

    var body: some View {
        let team = career.clubs[club]
        let observer = career.userClub ?? club
        let across = typeSize.isAccessibilitySize ? min(3, positions.count) : positions.count
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: across), spacing: 5) {
            ForEach(positions) { position in
                let depth = team.depth(at: position)
                let selected = position == selection
                let overall = depth.first.map { career.marketLine(for: $0, observer: observer).range }
                Button { selection = position } label: {
                    VStack(spacing: 3) {
                        Text(position.rawValue).font(.caption.weight(.bold))
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        if let starter = depth.first, let overall {
                            if !typeSize.isAccessibilitySize {
                                PlayerHeadshot(athlete: starter, career: career, affiliation: team.name)
                            }
                            RatingTag(range: overall)
                            Text(verbatim: starter.lastName).font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.6)
                        } else {
                            Text("Empty").font(.caption2).foregroundStyle(Color.secondary)
                        }
                        Text("\(depth.count) deep").font(.caption2).foregroundStyle(Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.vertical, 7).padding(.horizontal, 2)
                    .frame(maxWidth: .infinity)
                    .background(selected ? Color(uiColor: .secondarySystemFill) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(selected ? Color("PitchAccent") : Color(uiColor: .separator), lineWidth: selected ? 2 : 1)
                    }
                    .contentShape(Rectangle())
                }
                // Borderless lets each card take its own tap inside one list row.
                .buttonStyle(.borderless)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: position.rawValue))
                .accessibilityValue(Text(verbatim: depth.first.map { "\($0.name), overall \(overall ?? ""), \(depth.count) deep" } ?? "Empty"))
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("position-chip-\(position.rawValue)")
            }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 8, trailing: 12))
        .listRowSeparator(.hidden)
    }
}

/// A grip drag in progress: the order on screen while the finger is down, and how far the finger has already
/// been credited for the rows it passed.
struct DepthScoutingLine {
    let market: MarketLine
    let potential: PotentialRead
    let skills: [SkillReading]
}

struct DepthChartScouting {
    let players: [Int: DepthScoutingLine]
    let emergencyKicker: String?
}

actor DepthChartScoutingReader {
    func read(in career: Career, club: Int, position: Position, includeSkills: Bool,
              emergencyKicker: Athlete?) -> DepthChartScouting? {
        guard !Task.isCancelled else { return nil }
        let observer = career.userClub ?? club
        var players: [Int: DepthScoutingLine] = [:]
        for player in career.clubs[club].depth(at: position) {
            guard !Task.isCancelled else { return nil }
            players[player.id] = DepthScoutingLine(market: career.marketLine(for: player, observer: observer),
                                                   potential: career.potentialRead(of: player, observer: observer),
                                                   skills: includeSkills ? career.skillReadings(for: player, observer: observer) : [])
        }
        let kicker = emergencyKicker.map { player in
            career.userClub.map { career.nameWithUnbrokenOverall(player, observer: $0) } ?? player.name
        }
        guard !Task.isCancelled else { return nil }
        return DepthChartScouting(players: players, emergencyKicker: kicker)
    }
}

private struct DepthDrag: Equatable {
    let position: Position
    var ids: [Int]
    var base: CGFloat
}

/// One position's players in depth order as a table (#485). Each row has the player's face with his depth rank,
/// his name, and either his figures or every rating. The grip at a row's end drags him up or down.
struct DepthLadderSection: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dynamicTypeSize) private var typeSize
    let career: Career
    let club: Int
    let position: Position
    let editable: Bool
    @Binding var columns: DepthColumns
    let scouting: [Int: DepthScoutingLine]
    /// Opens a player's file.
    let open: (Athlete) -> Void
    @State private var drag: DepthDrag?
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 58

    private var listed: [Athlete] { career.clubs[club].depth(at: position) }

    /// The order on screen: the grip drag's while one is live or waiting to be saved, else the club's.
    private var players: [Athlete] {
        let listed = self.listed
        guard let drag, drag.position == position else { return listed }
        let moved = drag.ids.compactMap { id in listed.first { $0.id == id } }
        return moved.count == listed.count ? moved : listed
    }

    private var showsTable: Bool { !typeSize.isAccessibilitySize }

    var body: some View {
        let team = career.clubs[club]
        let players = self.players
        let jobs = position.startingJobs(in: team.plan)
        let readings = columns == .skills ? scouting.mapValues(\.skills) : [:]
        let labels = (players.first.flatMap { readings[$0.id] } ?? []).map(\.label)
        let best = bestRatings(readings, count: players.count)
        Section {
            if players.isEmpty {
                Text(verbatim: "No \(position.rawValue) on the roster. The coaches fill the job from another position until you sign, draft or trade for one.")
                    .font(.subheadline).foregroundStyle(Color.secondary)
            } else if showsTable {
                heads(columns == .skills ? labels.map(DepthColumns.short) : DepthColumns.figureHeads)
            }
            ForEach(Array(players.enumerated()), id: \.element.id) { rank, player in
                HStack(spacing: 4) {
                    Button { open(player) } label: {
                        DepthLadderRow(career: career, player: player, job: "\(position.rawValue)\(rank + 1)", rank: rank + 1,
                                       starter: rank < jobs, affiliation: team.name, scouting: scouting[player.id],
                                       columns: columns, readings: readings[player.id] ?? [], best: best, showsTable: showsTable)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("depth-\(player.id)")
                    if editable && players.count > 1 { grip(player, rank: rank, count: players.count) }
                }
                .frame(minHeight: rowHeight)
                .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 6))
                .swipeActions(edge: .leading) {
                    if editable && rank > 0 {
                        Button("Promote") { move(player.id, to: rank - 1) }.tint(.green)
                    }
                }
            }
            .onMove { from, destination in
                guard let source = from.first, editable else { return }
                move(players[source].id, to: destination > source ? destination - 1 : destination)
            }
            .moveDisabled(!editable)
            if players.count > 1 {
                NavigationLink {
                    DepthComparison(career: career, club: club, position: position)
                } label: {
                    Text("Compare players")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }
        } header: {
            header(jobs: jobs, count: players.count)
                // A saved move, or any other change to the club's order, ends the grip's own order.
                .onChange(of: listed.map(\.id)) { _, _ in drag = nil }
        } footer: {
            if columns == .skills && showsTable && !labels.isEmpty {
                Text(verbatim: labels.map { "\(DepthColumns.short($0)) \($0)" }.joined(separator: " · "))
            } else if career.userClub != club {
                Text("Overall, potential and ratings are your staff's read.")
            }
        }
    }

    private func header(jobs: Int, count: Int) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: position.depthTitle).font(.system(.title3, design: .serif).weight(.bold)).foregroundStyle(Color.primary)
                Text(verbatim: "\(jobs) \(jobs == 1 ? "starter" : "starters") · \(count) on roster")
                    .font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 8)
            Picker("Columns", selection: $columns) {
                ForEach(DepthColumns.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 170)
            .accessibilityIdentifier("depth-columns")
        }
        .textCase(nil)
        .padding(.bottom, 4)
    }

    private func heads(_ titles: [String]) -> some View {
        HStack(spacing: 4) {
            Text("Player").frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                Text(verbatim: title).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: columns == .skills ? DepthColumns.skillWidth : DepthColumns.figureWidths[index], alignment: .trailing)
            }
            if editable && listed.count > 1 { Color.clear.frame(width: 36, height: 1) }
        }
        .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 6))
        .accessibilityHidden(true)
    }

    /// The highest known rating in each skill column, so the table can mark who leads it.
    private func bestRatings(_ readings: [Int: [SkillReading]], count: Int) -> [Int: Int] {
        guard count > 1 else { return [:] }
        var best: [Int: Int] = [:]
        for reading in readings.values.joined() where reading.known {
            best[reading.id] = max(best[reading.id] ?? 0, reading.high)
        }
        return best
    }

    private func grip(_ player: Athlete, rank: Int, count: Int) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.body.weight(.semibold)).foregroundStyle(Color.secondary)
            .frame(width: 36, height: 44)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .global)
                    .onChanged { slide(player.id, travel: $0.translation.height) }
                    .onEnded { _ in settle(player.id) }
            )
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: "Reorder \(player.name)"))
            .accessibilityHint(Text("Drag up or down to change the depth order."))
            .accessibilityAction(named: Text("Move up")) { if rank > 0 { move(player.id, to: rank - 1) } }
            .accessibilityAction(named: Text("Move down")) { if rank < count - 1 { move(player.id, to: rank + 1) } }
            .accessibilityIdentifier("depth-grip-\(player.id)")
    }

    /// Moves the dragged player one row each time the finger passes most of a row.
    private func slide(_ id: Int, travel: CGFloat) {
        let live = drag?.position == position ? drag : nil
        var ids = live?.ids ?? listed.map(\.id)
        let base = live?.base ?? 0
        guard let at = ids.firstIndex(of: id) else { return }
        let moved = travel - base
        let step = moved > rowHeight * 0.7 ? 1 : (moved < -rowHeight * 0.7 ? -1 : 0)
        let to = min(max(at + step, 0), ids.count - 1)
        if to != at {
            ids.swapAt(at, to)
            withAnimation(.snappy(duration: 0.18)) {
                drag = DepthDrag(position: position, ids: ids, base: base + CGFloat(to - at) * rowHeight)
            }
        } else if live == nil {
            drag = DepthDrag(position: position, ids: ids, base: 0)
        }
    }

    /// Saves where the drag ended. The order on screen stays until the save lands, so the rows do not jump back.
    private func settle(_ id: Int) {
        guard let live = drag, live.position == position, let rank = live.ids.firstIndex(of: id),
              listed.firstIndex(where: { $0.id == id }) != rank else {
            drag = nil
            return
        }
        drag = DepthDrag(position: position, ids: live.ids, base: 0)
        move(id, to: rank)
    }

    private func move(_ id: Int, to rank: Int) {
        store.edit(feedback: .depthChart) { $0.moveOnDepthChart(id, to: rank, for: club) }
    }
}

/// A player's row on the depth chart: face with depth rank, name, age or injury, then his figures or ratings.
private struct DepthLadderRow: View {
    let career: Career
    let player: Athlete
    let job: String
    let rank: Int
    let starter: Bool
    let affiliation: String
    let scouting: DepthScoutingLine?
    let columns: DepthColumns
    let readings: [SkillReading]
    let best: [Int: Int]
    let showsTable: Bool

    var body: some View {
        let line = scouting?.market
        let potential = scouting?.potential
        let cap = career.market?.contracts[player.id].map { money($0.current) } ?? "–"
        let injured = player.weeksOut > 0
        HStack(spacing: 4) {
            if showsTable {
                PlayerHeadshot(athlete: player, career: career, affiliation: affiliation)
                    .overlay(alignment: .bottomLeading) { rankBadge.offset(x: -5, y: 4) }
                    .padding(.trailing, 5)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: showsTable ? player.shortName : "\(job) · \(player.name)")
                    .font(showsTable ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(Color.primary).lineLimit(showsTable ? 1 : nil).minimumScaleFactor(0.75)
                HStack(spacing: 3) {
                    // An icon and weight mark the injury, so color is not the only signal.
                    if injured { Image(systemName: "cross.case.fill").accessibilityHidden(true) }
                    Text(verbatim: injured ? "Out \(player.weeksOut) wk" : "Age \(player.age)").lineLimit(1)
                }
                .font(.caption.weight(injured ? .semibold : .regular)).monospacedDigit()
                .foregroundStyle(injured ? Color.primary : Color.secondary)
                if !showsTable {
                    FigureStrip(items: items(range: line?.range ?? "–", potential: potential?.text ?? "–", cap: cap))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsTable {
                if columns == .skills {
                    ForEach(readings) { reading in
                        let leads = reading.known && best[reading.id] == reading.high
                        Text(verbatim: reading.text)
                            .font(.footnote.weight(leads ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.5)
                            .padding(.vertical, 2)
                            .frame(width: DepthColumns.skillWidth, alignment: .trailing)
                            .overlay(alignment: .bottomTrailing) {
                                // The leader of a column is underlined as well as bold, so weight is not the only mark.
                                if leads { Capsule().fill(Color("PitchAccent")).frame(width: 18, height: 2) }
                            }
                    }
                } else {
                    RatingChip(range: line?.range ?? "–").frame(width: DepthColumns.figureWidths[0], alignment: .trailing)
                    Text(verbatim: potential?.peaked == true ? "Peak" : potential?.text ?? "–")
                        .foregroundStyle(potential?.peaked == true ? Color.secondary : Color.primary)
                        .frame(width: DepthColumns.figureWidths[1], alignment: .trailing)
                    Text(verbatim: cap).frame(width: DepthColumns.figureWidths[2], alignment: .trailing)
                }
            }
        }
        .font(.footnote).monospacedDigit().lineLimit(showsTable ? 1 : nil).minimumScaleFactor(0.7)
        // VoiceOver and the UI tests read one line: depth job, name and overall, then the figures.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(job) · \(line?.name ?? player.name)"
                                 + (line.map { " · \($0.overall)" } ?? "")
                                 + (injured ? ", out \(player.weeksOut) weeks" : "")))
        .accessibilityValue(Text(verbatim: "Age \(player.age)"
                                 + (potential.map { ", potential \($0.peaked ? "at peak" : $0.text)" } ?? "")
                                 + ", cap hit \(cap)"
                                 + (readings.isEmpty ? "" : ", " + readings.map { "\($0.label) \($0.text)" }.joined(separator: ", "))))
        .accessibilityAddTraits(.isButton)
    }

    private func items(range: String, potential: String, cap: String) -> [(label: String, value: String)] {
        if columns == .skills { return readings.map { (label: $0.label, value: $0.text) } }
        return [(label: "Overall", value: range), (label: "Potential", value: potential), (label: "Cap hit", value: cap)]
    }

    private var rankBadge: some View {
        Text(verbatim: String(rank))
            .font(.caption2.weight(.bold)).monospacedDigit()
            .foregroundStyle(starter ? Palette.prominentLabel : Color.primary)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(starter ? Color("PitchAccent") : Color(uiColor: .systemGray4), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(uiColor: .systemBackground), lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}
