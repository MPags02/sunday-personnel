import SwiftUI

/// The League wire (#497): league news, every filed move, retired players, the GM's career and coaching hires as
/// five tabs of tables, in place of five lists of sentences.
enum WireTab: String, CaseIterable, Identifiable {
    case news = "News", moves = "Moves", retired = "Retired", gm = "GM", coaches = "Coaches"
    var id: String { rawValue }
}

/// The Office's news link opens the wire on its News tab.
struct LeagueFeedRoom: View {
    let career: Career

    var body: some View { LeagueWireRoom(career: career) }
}

struct LeagueWireRoom: View {
    let career: Career
    /// False when the wire was opened from the almanac, which is then one step back.
    let almanacLink: Bool
    @State private var tab: WireTab

    init(career: Career, tab: WireTab = .news, almanacLink: Bool = true) {
        self.career = career
        self.almanacLink = almanacLink
        _tab = State(initialValue: tab)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("League wire section", selection: $tab) {
                ForEach(WireTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("wire-tabs")
            .padding(.horizontal, 16).padding(.vertical, 8)
            switch tab {
            case .news: WireNewsTab(career: career)
            case .moves: WireMovesTab(career: career)
            case .retired: WireRetiredTab(career: career)
            case .gm: WireGMTab(career: career)
            case .coaches: WireCoachesTab(career: career)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("League wire").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if almanacLink {
                    NavigationLink("Almanac") { LeagueHistoryRoom() }.accessibilityIdentifier("wire-almanac")
                }
            }
        }
    }
}

// MARK: - Shared pieces

/// A short capital label on a tinted ground: a headline's kind or a move's type.
struct WireTag: View {
    let text: String
    var tint: Color = Color.secondary

    var body: some View {
        Text(verbatim: text.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.primary).lineLimit(1)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(tint.opacity(0.22), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

/// A row's one figure with what it counts beneath it.
struct WireFigure: View {
    let value: String
    var caption: String? = nil
    var tint: Color = Color.primary

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(verbatim: value).font(.system(.subheadline, design: .serif).bold()).monospacedDigit()
                .foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.75)
            if let caption {
                Text(verbatim: caption).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
    }
}

/// One filter a row of chips offers.
struct WireChoice<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var id: Value { value }
}

/// A sideways row of filter buttons with one chosen.
struct WireChips<Value: Hashable>: View {
    let choices: [WireChoice<Value>]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(choices) { choice in
                    let chosen = choice.value == selection
                    Button {
                        selection = choice.value
                    } label: {
                        Text(verbatim: choice.title).font(.footnote.weight(.semibold))
                            .foregroundStyle(chosen ? Palette.prominentLabel : Color.primary)
                            .padding(.horizontal, 12).frame(minHeight: 34)
                            .background(chosen ? Color("PitchAccent") : Color(uiColor: .tertiarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier("wire-filter-\(choice.title)")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
}

/// A player's name and position as the wire's rows show them.
struct WireName {
    let name: String
    let position: Position?
}

/// What the wire's rows read about the players they name.
struct WirePeople {
    let known: AlmanacPeople
    let names: [Int: WireName]

    static let none = WirePeople(known: .none, names: [:])
}

extension LeagueHistoryReader {
    func wirePeople(in game: Career, players: [Int]) -> WirePeople {
        guard !Task.isCancelled, !players.isEmpty else { return .none }
        let ids = Set(players)
        let active = game.currentPersonnel(for: ids)
        let others = ids.subtracting(active.keys)
        var names = active.mapValues { entry in
            WireName(name: entry.player.name, position: entry.player.position)
        }
        if !others.isEmpty {
            for retiree in game.retirees ?? [] where others.contains(retiree.id) {
                names[retiree.id] = WireName(name: retiree.athlete.name, position: retiree.athlete.position)
            }
            for id in others where names[id] == nil {
                guard !Task.isCancelled else { return .none }
                let rows = game.priorSeasons(id)
                if let name = rows.last(where: { $0.name != nil })?.name {
                    names[id] = WireName(name: name, position: rows.last(where: { $0.position != nil })?.position)
                }
            }
        }
        let known = almanacPeople(in: game, active: active)
        return Task.isCancelled ? .none : WirePeople(known: known, names: names)
    }
}

/// Consecutive rows under one heading.
private struct WireGroup<Row>: Identifiable {
    let id: Int
    let heading: String
    var rows: [Row]
}

/// Groups rows that share a heading, keeping their order.
private func wireGroups<Row>(_ rows: [Row], by heading: (Row) -> String) -> [WireGroup<Row>] {
    var groups: [WireGroup<Row>] = []
    for row in rows {
        let title = heading(row)
        if groups.last?.heading == title {
            groups[groups.count - 1].rows.append(row)
        } else {
            groups.append(WireGroup(id: groups.count, heading: title, rows: [row]))
        }
    }
    return groups
}

/// A club's crest at the size of a table cell, or a dash for no club.
private struct WireCrest: View {
    let club: Int?

    var body: some View {
        if let club {
            ClubCrest(club: club).frame(width: 22, height: 22)
        } else {
            Text(verbatim: "–").font(.caption).foregroundStyle(Color.secondary).frame(width: 22, height: 22)
        }
    }
}

// MARK: - News

private enum WireNewsFilter: String, CaseIterable {
    case all = "All", mine = "My club", contract = "Contracts", holdout = "Holdouts", record = "Records"
    case milestone = "Milestones", retirement = "Retired", honors = "Honors"

    var kind: LeagueHeadline.Kind? {
        switch self {
        case .all, .mine: return nil
        case .contract: return .contract
        case .holdout: return .holdout
        case .record: return .record
        case .milestone: return .milestone
        case .retirement: return .retirement
        case .honors: return .honors
        }
    }
}

private func wireTint(_ kind: LeagueHeadline.Kind) -> Color {
    switch kind {
    case .contract: return Color("PitchAccent")
    case .holdout: return Color(uiColor: .systemOrange)
    case .record, .honors: return Color(uiColor: .systemYellow)
    case .milestone: return Color(uiColor: .systemBlue)
    case .retirement: return Color(uiColor: .systemGray)
    }
}

/// What the news table was read for: it is read again when any of these moves.
private struct WireNewsRequest: Equatable {
    let careerID: UUID
    let year, week: Int
    let phase: LeaguePhase?
    let wireCounts: [Int]
    let completedSeasons, retiredPlayers: Int

    init(_ career: Career) {
        careerID = career.id
        year = career.year
        week = career.week
        phase = career.market?.phase
        let year = career.year
        wireCounts = ((year - 1)...(year + 1)).map { career.market?.transactionCount(in: $0) ?? 0 }
        completedSeasons = career.history.count
        retiredPlayers = career.retirees?.count ?? 0
    }
}

private struct WireNewsTab: View {
    let career: Career
    @State private var filter = WireNewsFilter.all
    @State private var loaded: (request: WireNewsRequest, headlines: [LeagueHeadline], people: WirePeople)?

    var body: some View {
        let request = WireNewsRequest(career)
        let current = loaded.flatMap { $0.request == request ? $0 : nil }
        let people = current?.people ?? .none
        let shown = (current?.headlines ?? []).filter { headline in
            switch filter {
            case .all: return true
            case .mine: return headline.clubID != nil && headline.clubID == career.userClub
            default: return headline.kind == filter.kind
            }
        }
        let choices = WireNewsFilter.allCases.filter { $0 != .mine || career.userClub != nil }
        List {
            Section {
                WireChips(choices: choices.map { WireChoice(value: $0, title: $0.rawValue) }, selection: $filter)
            }
            ForEach(wireGroups(shown, by: { $0.period })) { group in
                Section(group.heading) {
                    ForEach(group.rows) { headline in WireHeadlineLink(career: career, headline: headline, people: people) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .task(id: request) {
            guard loaded?.request != request,
                  let headlines = await LeagueHistoryReader.shared.headlines(in: career), !Task.isCancelled else { return }
            let people = await LeagueHistoryReader.shared.wirePeople(in: career, players: headlines.compactMap(\.playerID))
            guard !Task.isCancelled else { return }
            loaded = (request, headlines, people)
        }
        .overlay {
            if current == nil {
                ProgressView("Loading league news…")
            } else if shown.isEmpty {
                ContentUnavailableView("No league headlines yet", systemImage: "newspaper")
            }
        }
    }
}

/// One headline as a table row that opens what it is about: the player's file, the club's report or the honors.
/// The League wire's News tab and the Office's news desk draw the same row.
struct WireHeadlineLink: View {
    let career: Career
    let headline: LeagueHeadline
    let people: WirePeople

    @ViewBuilder var body: some View {
        if let player = headline.playerID {
            HonoreeLink(game: career, player: player) { row }
                .accessibilityIdentifier("league-feed-\(headline.id)")
        } else if let club = headline.clubID, career.clubs.indices.contains(club) {
            NavigationLink { ClubReportRoom(career: career, club: club) } label: { row }
        } else if headline.kind == .honors {
            NavigationLink { SeasonHonorsRoom(game: career, year: headline.year) } label: { row }
                .accessibilityIdentifier("league-feed-\(headline.id)")
        } else {
            row
        }
    }

    private var row: some View {
        let player = headline.playerID
        let person = player.flatMap { people.names[$0] }
        let club = headline.clubID.flatMap { career.clubs.indices.contains($0) ? $0 : nil }
        let title = person?.name ?? (headline.kind == .honors ? "All-Pro and Pro Bowl" : club.map { career.clubs[$0].name })
        let place = [person?.position?.rawValue, club.map { almanacShortClub(career, $0) }].compactMap { $0 }
            .joined(separator: " · ")
        return HStack(spacing: 8) {
            if let player, person != nil {
                PlayerFace(career: career, player: player, club: club).accessibilityHidden(true)
            } else if let club {
                ClubCrest(club: club).frame(width: 30, height: 30)
            } else {
                Image(systemName: "rosette").font(.title3).foregroundStyle(Palette.goldInk).frame(width: 30, height: 30)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                if let title {
                    HStack(spacing: 6) {
                        Text(verbatim: title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        if let player, let chip = people.known.chips[player] { RatingChip(range: chip) }
                    }
                } else {
                    // A headline about someone no longer on file keeps its sentence.
                    Text(verbatim: headline.summary).font(.subheadline).foregroundStyle(Color.primary)
                }
                HStack(spacing: 6) {
                    WireTag(text: headline.kind.rawValue, tint: wireTint(headline.kind))
                    if !place.isEmpty {
                        Text(verbatim: place).font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
            Spacer(minLength: 4)
            if title != nil, let figure = headline.figure {
                WireFigure(value: figure, caption: headline.caption,
                           tint: headline.kind == .record || headline.kind == .honors ? Palette.goldInk : Color.primary)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// The latest league headlines on the Office's news desk (#518), so the desk has news of its own. Each row opens
/// what it is about, as on the wire.
struct OfficeWireBrief: View {
    let career: Career
    var count = 3
    @State private var loaded: (request: WireNewsRequest, headlines: [LeagueHeadline], people: WirePeople)?

    var body: some View {
        let request = WireNewsRequest(career)
        let current = loaded.flatMap { $0.request == request ? $0 : nil }
        VStack(spacing: 0) {
            if let current {
                if current.headlines.isEmpty {
                    Text("No league headlines yet.").font(.subheadline).foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                ForEach(current.headlines) { headline in
                    WireHeadlineLink(career: career, headline: headline, people: current.people).buttonStyle(.plain)
                    Divider()
                }
            } else {
                ProgressView("Loading league news…").frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let all = await LeagueHistoryReader.shared.headlines(in: career), !Task.isCancelled else { return }
            let latest = Array(all.prefix(count))
            let people = await LeagueHistoryReader.shared.wirePeople(in: career, players: latest.compactMap(\.playerID))
            guard !Task.isCancelled else { return }
            loaded = (request, latest, people)
        }
    }
}


// MARK: - Moves

private func wireTint(_ kind: WireMoveKind) -> Color {
    switch kind {
    case .signed, .extended, .tagged, .option, .activated: return Color("PitchAccent")
    case .traded, .drafted, .restructured: return Color(uiColor: .systemBlue)
    case .released, .holdout: return Color(uiColor: .systemOrange)
    case .claimed: return Color(uiColor: .systemYellow)
    case .injured, .practice, .staff, .note: return Color(uiColor: .systemGray)
    }
}

private struct WireMoveReference: Identifiable {
    let id: Int
    let offset: Int
}

private struct WireMoveScope {
    let total: Int
    let counts: [WireMoveKind: Int]
    let all: [WireGroup<WireMoveReference>]
    let byKind: [WireMoveKind: [WireGroup<WireMoveReference>]]

    init(references: [WireMoveReference], rows: [WireMove], periods: [String]) {
        let kinds = Dictionary(grouping: references) { rows[$0.offset].kind }
        func period(_ row: WireMoveReference) -> String { periods[row.offset] }
        total = references.count
        counts = kinds.mapValues(\.count)
        all = wireGroups(references, by: period)
        byKind = kinds.mapValues { wireGroups($0, by: period) }
    }

    func groups(for kind: WireMoveKind?) -> [WireGroup<WireMoveReference>] {
        if let kind { return byKind[kind] ?? [] }
        return all
    }
}

private struct WireMoveTable {
    let rows: [WireMove]
    let people: WirePeople
    let league: WireMoveScope
    let userClub: WireMoveScope?
}

extension LeagueHistoryReader {
    fileprivate func wireMoves(in game: Career, year: Int) -> WireMoveTable? {
        guard let rows = try? game.wireMoves(in: year, checkingCancellation: Task.checkCancellation), !Task.isCancelled else {
            return nil
        }
        let players = rows.compactMap(\.player) + rows.flatMap { $0.sides.flatMap { $0.pieces.compactMap(\.player) } }
        // Names come with the rows; only the overalls and current clubs are read here.
        let people = WirePeople(known: almanacPeople(in: game, players: players), names: [:])
        guard !Task.isCancelled else { return nil }
        let references = rows.enumerated().map { WireMoveReference(id: $0.element.id, offset: $0.offset) }
        let periods = rows.map(\.period)
        let league = WireMoveScope(references: references, rows: rows, periods: periods)
        let userClub = game.userClub.map { club in
            WireMoveScope(references: references.filter { rows[$0.offset].involves(club) }, rows: rows, periods: periods)
        }
        return Task.isCancelled ? nil : WireMoveTable(rows: rows, people: people, league: league, userClub: userClub)
    }
}

private struct WireAmount {
    let value: String
    let caption: String?
}

private struct WireMovesTab: View {
    private struct Request: Equatable {
        let career: UUID
        let year, count, week: Int
        let phase: LeaguePhase?
    }

    let career: Career
    @State private var year: Int?
    @State private var mine = false
    @State private var kind: WireMoveKind?
    @State private var open: Set<Int> = []
    @State private var loaded: (request: Request, table: WireMoveTable)?

    var body: some View {
        let years = (career.market?.transactionYears ?? []).sorted()
        if let shown = year.flatMap({ years.contains($0) ? $0 : nil }) ?? years.last {
            let request = Request(career: career.id, year: shown, count: career.market?.transactionCount(in: shown) ?? 0,
                                  week: career.week, phase: career.market?.phase)
            let current = loaded.flatMap { $0.request == request ? $0.table : nil }
            let scoped = current.map { mine ? ($0.userClub ?? $0.league) : $0.league }
            let groups = scoped?.groups(for: kind) ?? []
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    step("chevron.left", to: years.last { $0 < shown }, label: "Previous year", id: "wire-year-previous")
                    Text(verbatim: String(shown)).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                        .frame(minWidth: 58).accessibilityIdentifier("wire-year")
                    step("chevron.right", to: years.first { $0 > shown }, label: "Next year", id: "wire-year-next")
                    Spacer(minLength: 8)
                    if career.userClub != nil {
                        Toggle("My club", isOn: $mine).toggleStyle(.button).font(.footnote.weight(.semibold))
                            .accessibilityIdentifier("wire-moves-my-club")
                    }
                }
                .padding(.horizontal, 12)
                tiles(scoped)
                List {
                    if let current {
                        ForEach(groups) { group in
                            Section(group.heading) {
                                ForEach(group.rows) { row in
                                    entry(current.rows[row.offset], people: current.people)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .overlay {
                    if current == nil {
                        ProgressView("Loading transactions…")
                    } else if groups.isEmpty {
                        ContentUnavailableView("No moves to show", systemImage: "arrow.left.arrow.right")
                    }
                }
            }
            .task(id: request) {
                guard loaded?.request != request,
                      let read = await LeagueHistoryReader.shared.wireMoves(in: career, year: shown), !Task.isCancelled else { return }
                open = []
                loaded = (request, read)
            }
        } else {
            ContentUnavailableView("No transactions on file yet", systemImage: "arrow.left.arrow.right")
                .frame(maxHeight: .infinity)
        }
    }

    private func step(_ symbol: String, to target: Int?, label: String, id: String) -> some View {
        Button {
            if let target {
                year = target
                kind = nil
            }
        } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44)
        }
        .disabled(target == nil)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    /// One count per kind of move this year; tapping a count shows only those rows.
    private func tiles(_ scoped: WireMoveScope?) -> some View {
        let counts = scoped?.counts ?? [:]
        let kinds = WireMoveKind.allCases.filter { (counts[$0] ?? 0) > 0 }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                tile(nil, title: "All", count: scoped?.total ?? 0)
                ForEach(kinds) { tile($0, title: $0.rawValue, count: counts[$0] ?? 0) }
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
    }

    private func tile(_ value: WireMoveKind?, title: String, count: Int) -> some View {
        let chosen = kind == value
        return Button {
            kind = value
        } label: {
            VStack(spacing: 1) {
                Text(verbatim: String(count)).font(.system(.headline, design: .serif)).monospacedDigit()
                    .foregroundStyle(Color.primary)
                Text(verbatim: title).font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
            }
            .padding(.horizontal, 10).frame(minWidth: 64, minHeight: 48)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                if chosen {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("PitchAccent"), lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title), \(count)"))
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("wire-moves-\(title)")
    }

    @ViewBuilder private func entry(_ move: WireMove, people: WirePeople) -> some View {
        if move.kind == .traded, move.sides.count == 2 {
            trade(move, people: people)
        } else if let player = move.player, let name = move.name {
            HonoreeLink(game: career, player: player) {
                HStack(spacing: 8) {
                    PlayerFace(career: career, player: player, club: move.to ?? move.from).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(verbatim: name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                            if let chip = people.known.chips[player] { RatingChip(range: chip) }
                        }
                        HStack(spacing: 6) {
                            WireTag(text: move.kind.tag, tint: wireTint(move.kind))
                            Text(verbatim: route(move)).font(.caption).foregroundStyle(Color.secondary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    Spacer(minLength: 4)
                    if let figure = figure(move) { WireFigure(value: figure.value, caption: figure.caption) }
                }
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier("wire-move-\(move.year)-\(move.id)")
        } else {
            // A notice with no player on file, such as a staff hire or compensatory picks, keeps its sentence.
            HStack(alignment: .top, spacing: 8) {
                WireTag(text: move.kind.tag, tint: wireTint(move.kind))
                Text(verbatim: move.summary).font(.subheadline).foregroundStyle(Color.primary)
            }
            .frame(minHeight: 44, alignment: .leading)
        }
    }

    /// "WR · Otters to Elk", or the one club the move names.
    private func route(_ move: WireMove) -> String {
        var parts: [String] = []
        if let position = move.position { parts.append(position.rawValue) }
        let from = move.from.map { almanacShortClub(career, $0) }, to = move.to.map { almanacShortClub(career, $0) }
        if let from, let to, from != to {
            parts.append("\(from) to \(to)")
        } else if let club = to ?? from {
            parts.append(club)
        }
        return parts.joined(separator: " · ")
    }

    /// The one number a move's row shows and what it counts.
    private func figure(_ move: WireMove) -> WireAmount? {
        switch move.kind {
        case .released:
            if let dead = move.dead { return WireAmount(value: money(dead), caption: "Dead money") }
            return nil
        case .injured:
            if let weeks = move.weeks { return WireAmount(value: "\(weeks) wk", caption: "Projected") }
            return nil
        case .drafted:
            if let pick = move.pick { return WireAmount(value: "#\(pick)", caption: "Pick") }
            return nil
        case .restructured:
            if let room = move.annual { return WireAmount(value: money(room), caption: "Cap room") }
            return nil
        default:
            var terms = Career.wireTerms(years: move.years, guaranteed: move.guaranteed)
            if terms == nil, let weeks = move.weeks { terms = "\(weeks) \(weeks == 1 ? "week" : "weeks")" }
            if let annual = move.annual { return WireAmount(value: money(annual), caption: terms ?? "Per year") }
            if let terms { return WireAmount(value: terms, caption: nil) }
            return nil
        }
    }

    @ViewBuilder private func trade(_ move: WireMove, people: WirePeople) -> some View {
        let expanded = open.contains(move.id)
        Button {
            if expanded { open.remove(move.id) } else { open.insert(move.id) }
        } label: {
            HStack(spacing: 8) {
                HStack(spacing: -4) {
                    ForEach(move.sides) { ClubCrest(club: $0.club).frame(width: 26, height: 26) }
                }
                .frame(width: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: move.sides.map { almanacShortClub(career, $0.club) }.joined(separator: " · "))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 6) {
                        WireTag(text: move.kind.tag, tint: wireTint(move.kind))
                        Text(verbatim: move.sides.map { String($0.pieces.count) }.joined(separator: " for "))
                            .font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(uiColor: .tertiaryLabel)).rotationEffect(.degrees(expanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("wire-trade-\(move.year)-\(move.id)")
        .accessibilityValue(expanded ? "Open" : "Closed")
        if expanded {
            ForEach(move.sides) { side in
                HStack(spacing: 6) {
                    ClubCrest(club: side.club).frame(width: 18, height: 18)
                    AlmanacLabel(text: "\(almanacShortClub(career, side.club)) received")
                }
                .padding(.leading, 12)
                ForEach(side.pieces) { piece in
                    if let player = piece.player {
                        HonoreeLink(game: career, player: player) {
                            AlmanacPlayerRow(game: career, player: player, club: side.club, name: piece.name,
                                             detail: piece.position?.rawValue ?? "", chip: people.known.chips[player]) { EmptyView() }
                        }
                        .padding(.leading, 12)
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "ticket").foregroundStyle(Color.secondary).frame(width: 30).accessibilityHidden(true)
                            Text(verbatim: piece.name).font(.subheadline).foregroundStyle(Color.primary)
                        }
                        .padding(.leading, 12)
                    }
                }
            }
        }
    }
}

// MARK: - Retired

private enum WireRetiredSort: String, CaseIterable {
    case year = "Ret", seasons = "Sea", proBowls = "PB", allPros = "AP", stat = "Career"

    var width: CGFloat {
        switch self {
        case .year: return 40
        case .seasons, .proBowls, .allPros: return 28
        case .stat: return 58
        }
    }

    var spoken: String {
        switch self {
        case .year: return "Retired"
        case .seasons: return "Seasons"
        case .proBowls: return "Pro Bowls"
        case .allPros: return "All-Pro teams"
        case .stat: return "Career statistic"
        }
    }

    func value(_ line: RetiredCareerLine) -> Double {
        switch self {
        case .year: return Double(line.year)
        case .seasons: return Double(line.seasons)
        case .proBowls: return Double(line.proBowls)
        case .allPros: return Double(line.allPros)
        case .stat: return line.stat ?? -1
        }
    }
}

private struct WireRetiredFile {
    let index: Int
    let club: String
}

private struct WireRetiredData {
    let lines: [RetiredCareerLine]
    let files: [Int: WireRetiredFile]
}

extension LeagueHistoryReader {
    fileprivate func retiredCareers(in game: Career) -> WireRetiredData? {
        guard let lines = try? game.retiredCareers(checkingCancellation: Task.checkCancellation), !Task.isCancelled else {
            return nil
        }
        var files: [Int: WireRetiredFile] = [:]
        for (index, retiree) in (game.retirees ?? []).enumerated() {
            guard !Task.isCancelled else { return nil }
            files[retiree.id] = WireRetiredFile(index: index, club: game.retirementClub(retiree))
        }
        return WireRetiredData(lines: lines, files: files)
    }

    fileprivate func retiredRows(in directory: WireRetiredData, matching request: WireRetiredSearch) -> [RetiredCareerLine]? {
        var rows: [RetiredCareerLine] = []
        for line in directory.lines {
            guard !Task.isCancelled else { return nil }
            if request.ownClub, line.club != request.userClub { continue }
            if request.hallOnly, line.hallOfFame == nil { continue }
            if !request.terms.isEmpty {
                let club = directory.files[line.player]?.club ?? ""
                let year = String(line.year)
                guard request.terms.allSatisfy({ term in
                    line.name.localizedStandardContains(term) || line.position.rawValue.localizedStandardContains(term)
                        || club.localizedStandardContains(term) || year.localizedStandardContains(term)
                }) else { continue }
            }
            rows.append(line)
        }
        guard !Task.isCancelled else { return nil }
        guard request.sort != .year else { return rows }
        // The archive arrives newest first. Ties keep their original order.
        let ranked = rows.enumerated().map { (offset: $0.offset, value: request.sort.value($0.element), line: $0.element) }
        let sorted = ranked.sorted { a, b in a.value != b.value ? a.value > b.value : a.offset < b.offset }
        return Task.isCancelled ? nil : sorted.map(\.line)
    }
}

private struct WireRetiredRead: Equatable {
    let career: UUID
    let year, completedSeasons, retirements, hallVotes: Int

    init(_ game: Career) {
        career = game.id
        year = game.year
        completedSeasons = game.history.count
        retirements = game.retirees?.count ?? 0
        hallVotes = game.hallOfFame?.count ?? 0
    }
}

private struct WireRetiredSearch: Equatable {
    let directory: WireRetiredRead
    let terms: [String]
    let ownClub: Bool
    let userClub: Int?
    let hallOnly: Bool
    let sort: WireRetiredSort

    var isUnfiltered: Bool { terms.isEmpty && !ownClub && !hallOnly && sort == .year }
}

private struct WireRetiredTab: View {
    let career: Career
    @State private var query = ""
    @State private var ownClub = false
    @State private var hallOnly = false
    @State private var sort = WireRetiredSort.year
    @State private var loaded: (request: WireRetiredRead, data: WireRetiredData)?
    @State private var matches: (request: WireRetiredSearch, rows: [RetiredCareerLine])?

    var body: some View {
        let read = WireRetiredRead(career)
        let data = loaded.flatMap { $0.request == read ? $0.data : nil }
        let search = WireRetiredSearch(directory: read, terms: query.split(whereSeparator: \.isWhitespace).map(String.init),
                                       ownClub: ownClub, userClub: career.userClub, hallOnly: hallOnly, sort: sort)
        let request = data != nil && !search.isUnfiltered ? search : nil
        let ordered = search.isUnfiltered ? data?.lines : matches.flatMap { $0.request == search ? $0.rows : nil }
        List {
            Section {
                if career.userClub != nil { Toggle("My club only", isOn: $ownClub) }
                Toggle("Hall of Fame only", isOn: $hallOnly)
            }
            Section {
                if let ordered, ordered.isEmpty {
                    if !search.terms.isEmpty { ContentUnavailableView.search(text: query) }
                    else if ownClub || hallOnly {
                        ContentUnavailableView("No retired players match", systemImage: "person.slash",
                                               description: Text("Turn off a filter above to see the whole league."))
                    } else {
                        ContentUnavailableView("No retired players yet", systemImage: "person.slash",
                                               description: Text("Players who retire after each season are listed here."))
                    }
                }
                ForEach(ordered ?? []) { line in row(line, data: data) }
            } header: {
                HStack(spacing: 0) {
                    if let ordered {
                        AlmanacLabel(text: "\(ordered.count) \(ordered.count == 1 ? "player" : "players")")
                    }
                    Spacer(minLength: 4)
                    ForEach(WireRetiredSort.allCases, id: \.self) { column in
                        Button {
                            sort = column
                        } label: {
                            Text(verbatim: column.rawValue.uppercased() + (sort == column ? " ▾" : ""))
                                .font(.caption2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(sort == column ? Color.primary : Color.secondary)
                                .frame(width: column.width, alignment: .trailing).frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Sort by \(column.spoken)")
                        .accessibilityAddTraits(sort == column ? .isSelected : [])
                        .accessibilityIdentifier("retired-sort-\(column.rawValue)")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if ordered == nil {
                ProgressView(data == nil ? "Loading retired players…" : "Searching retired players…")
            }
        }
        .task(id: read) {
            guard loaded?.request != read, let data = await LeagueHistoryReader.shared.retiredCareers(in: career),
                  !Task.isCancelled else { return }
            loaded = (read, data)
        }
        .task(id: request) {
            guard let request, let data else {
                if !Task.isCancelled { matches = nil }
                return
            }
            guard matches?.request != request,
                  let rows = await LeagueHistoryReader.shared.retiredRows(in: data, matching: request),
                  !Task.isCancelled else { return }
            matches = (request, rows)
        }
        .searchable(text: $query, prompt: "Player, position, last club or year")
    }

    @ViewBuilder private func row(_ line: RetiredCareerLine, data: WireRetiredData?) -> some View {
        let label = HStack(spacing: 0) {
            PlayerFace(career: career, player: line.player, club: line.club).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: line.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                HStack(spacing: 5) {
                    Text(verbatim: "\(line.position.rawValue) · \(almanacShortClub(career, line.club))")
                        .font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.75)
                    if line.hallOfFame != nil { WireTag(text: "HOF", tint: Color(uiColor: .systemYellow)) }
                }
            }
            .padding(.leading, 8)
            Spacer(minLength: 2)
            Group {
                Text(verbatim: String(line.year)).frame(width: WireRetiredSort.year.width, alignment: .trailing)
                Text(verbatim: String(line.seasons)).frame(width: WireRetiredSort.seasons.width, alignment: .trailing)
                Text(verbatim: String(line.proBowls)).frame(width: WireRetiredSort.proBowls.width, alignment: .trailing)
                Text(verbatim: String(line.allPros)).frame(width: WireRetiredSort.allPros.width, alignment: .trailing)
            }
            .font(.footnote).monospacedDigit().foregroundStyle(Color.primary)
            WireFigure(value: line.stat.map { wireCount($0) } ?? "–", caption: line.statLabel)
                .frame(width: WireRetiredSort.stat.width, alignment: .trailing)
        }
        .frame(minHeight: 44)
        if let index = data?.files[line.player]?.index, let retirees = career.retirees,
           retirees.indices.contains(index), retirees[index].id == line.player {
            NavigationLink { AthleteCard(athlete: retirees[index].athlete, line: nil) } label: { label }
                .accessibilityIdentifier("retired-player-\(line.player)")
        } else {
            // No card on file: his career sheet from the record (#500).
            HonoreeLink(game: career, player: line.player) { label }
                .accessibilityIdentifier("retired-player-\(line.player)")
        }
    }
}

/// "13,870", or "118.5" for a count kept in halves.
private func wireCount(_ value: Double) -> String {
    value == value.rounded() ? Int(value).formatted(.number.locale(Locale(identifier: "en_US"))) : String(format: "%.1f", value)
}

// MARK: - GM

extension LeagueHistoryReader {
    fileprivate func gmHistory(in game: Career) -> GMHistory? {
        guard !Task.isCancelled else { return nil }
        let history = game.gmHistory
        return Task.isCancelled ? nil : history
    }
}

private struct WireGMTab: View {
    private struct Request: Equatable {
        let career: UUID
        let year, week, seasons, events: Int
        let club: Int?
    }

    let career: Career
    @State private var picked: Int?
    @State private var loaded: (request: Request, history: GMHistory)?

    var body: some View {
        let request = Request(career: career.id, year: career.year, week: career.week, seasons: career.history.count,
                              events: career.staffOffice?.jobs.count ?? 0, club: career.userClub)
        let history = loaded.flatMap { $0.request == request ? $0.history : nil }
        List {
            if let history {
                if history.tenures.isEmpty && history.otherEvents.isEmpty {
                    ContentUnavailableView("No GM career on file yet", systemImage: "person.text.rectangle")
                } else {
                    content(history)
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if history == nil { ProgressView("Loading GM career…") }
        }
        .task(id: request) {
            guard loaded?.request != request, let history = await LeagueHistoryReader.shared.gmHistory(in: career),
                  !Task.isCancelled else { return }
            loaded = (request, history)
        }
    }

    @ViewBuilder private func content(_ history: GMHistory) -> some View {
        let games = history.wins + history.losses + history.ties
        let share = games == 0 ? "–" : String(format: "%.3f", (Double(history.wins) + Double(history.ties) / 2) / Double(games))
            .replacingOccurrences(of: "0.", with: ".")
        Section {
            HStack(spacing: 6) {
                AlmanacTile(label: "Record", value: history.ties == 0 ? "\(history.wins)–\(history.losses)"
                            : "\(history.wins)–\(history.losses)–\(history.ties)",
                            detail: "\(history.seasonCount) \(history.seasonCount == 1 ? "season" : "seasons")")
                AlmanacTile(label: "Win pct", value: share)
                AlmanacTile(label: "Playoffs", value: "\(history.playoffWins)–\(history.playoffLosses)",
                            detail: "\(history.playoffSeasons) \(history.playoffSeasons == 1 ? "trip" : "trips")")
                AlmanacTile(label: "Titles", value: String(history.titles),
                            tint: history.titles == 0 ? Color.primary : Palette.goldInk)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        }
        .accessibilityIdentifier("gm-career-totals")

        let shown = history.tenures.first { $0.id == picked } ?? history.tenures.first
        if !history.tenures.isEmpty {
            Section {
                ForEach(history.tenures) { tenure in
                    Button {
                        picked = tenure.id
                    } label: {
                        HStack(spacing: 8) {
                            ClubCrest(club: tenure.club).frame(width: 30, height: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: career.clubs[tenure.club].name).font(.system(.subheadline, design: .serif).bold())
                                    .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
                                Text(verbatim: tenure.years).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            WireWinBars(tenure: tenure)
                            WireFigure(value: tenure.regularSeason, caption: tenure.championships)
                                .frame(minWidth: 64, alignment: .trailing)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(tenure.id == shown?.id && history.tenures.count > 1
                                       ? Color("PitchAccent").opacity(0.14) : Color(uiColor: .secondarySystemGroupedBackground))
                    .accessibilityAddTraits(tenure.id == shown?.id ? .isSelected : [])
                    .accessibilityIdentifier("gm-tenure-\(tenure.id)")
                }
            } header: {
                Text("Clubs")
            } footer: {
                Text("Each bar is a season: taller for more wins, green for a playoff trip, gold for a title.")
            }
        }

        if let shown, shown.live != nil || !shown.seasons.isEmpty {
            Section {
                if let live = shown.live {
                    seasonRow(year: career.year, record: live.label, division: nil, seed: nil, result: "In progress", gold: false,
                              quiet: true)
                }
                ForEach(shown.seasons) { season in
                    seasonRow(year: season.year, record: season.standing.label, division: season.divisionFinish, seed: season.seed,
                              result: season.result, gold: shown.titles.contains(season.year), quiet: season.seed == nil)
                }
            } header: {
                HStack(spacing: 6) {
                    AlmanacLabel(text: "Year").frame(width: 44, alignment: .leading)
                    AlmanacLabel(text: "W-L").frame(width: 54, alignment: .leading)
                    AlmanacLabel(text: "Div").frame(width: 34, alignment: .leading)
                    AlmanacLabel(text: "Seed").frame(width: 30, alignment: .leading)
                    AlmanacLabel(text: "Finish")
                    Spacer(minLength: 0)
                }
            }
        }

        if !history.log.isEmpty || !history.otherEvents.isEmpty {
            Section("Career log") {
                ForEach(history.log) { event in
                    HStack(spacing: 8) {
                        Text(verbatim: String(event.year)).font(.subheadline.weight(.bold)).monospacedDigit()
                            .frame(width: 44, alignment: .leading)
                        WireTag(text: event.kind.rawValue, tint: tint(event.kind)).frame(width: 84, alignment: .leading)
                        ClubCrest(club: event.club).frame(width: 22, height: 22)
                        Text(verbatim: almanacShortClub(career, event.club)).font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
                        Spacer(minLength: 4)
                        if let record = event.record {
                            Text(verbatim: record).font(.subheadline).monospacedDigit().foregroundStyle(Color.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                ForEach(Array(history.otherEvents.enumerated()), id: \.offset) { _, event in
                    Text(verbatim: event).font(.subheadline)
                }
            }
        }
    }

    private func tint(_ kind: GMCareerEvent.Kind) -> Color {
        switch kind {
        case .hired: return Color("PitchAccent")
        case .dismissed: return Color(uiColor: .systemOrange)
        case .retired: return Color(uiColor: .systemGray)
        case .champion: return Color(uiColor: .systemYellow)
        case .playoffs: return Color(uiColor: .systemBlue)
        }
    }

    private func seasonRow(year: Int, record: String, division: Int?, seed: Int?, result: String, gold: Bool,
                           quiet: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: String(year)).fontWeight(.bold).monospacedDigit().frame(width: 44, alignment: .leading)
            Text(verbatim: record).monospacedDigit().frame(width: 54, alignment: .leading)
            Text(verbatim: division.map(almanacOrdinal) ?? "–").foregroundStyle(Color.secondary).frame(width: 34, alignment: .leading)
            Text(verbatim: seed.map(String.init) ?? "–").monospacedDigit().foregroundStyle(Color.secondary)
                .frame(width: 30, alignment: .leading)
            Text(verbatim: result).foregroundStyle(gold ? Palette.goldInk : (quiet ? Color.secondary : Color.primary))
                .lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

/// A tenure's seasons as bars, oldest first: height for wins, color for how the season ended.
private struct WireWinBars: View {
    let tenure: GMClubTenure

    var body: some View {
        let seasons = Array(tenure.seasons.prefix(12).reversed())
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(seasons) { season in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(tenure.titles.contains(season.year) ? Palette.goldInk
                          : (season.seed != nil ? Color("PitchAccent") : Color(uiColor: .systemGray3)))
                    .frame(width: 6, height: max(3, CGFloat(season.standing.wins) * 1.7))
            }
            if let live = tenure.live {
                RoundedRectangle(cornerRadius: 1.5).strokeBorder(Color.secondary, lineWidth: 1)
                    .frame(width: 6, height: max(3, CGFloat(live.wins) * 1.7))
            }
        }
        .frame(height: 30, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

// MARK: - Coaches

private enum WireCoachFilter: String, CaseIterable {
    case all = "All", mine = "My club", head = "Head coach", coordinators = "Coordinators"
}

private struct WireCoachesTab: View {
    let career: Career
    @State private var filter = WireCoachFilter.all

    var body: some View {
        let moves = Array((career.staffOffice?.appointments ?? []).reversed().enumerated()).filter { _, move in
            switch filter {
            case .all: return true
            case .mine: return move.club == career.userClub || (move.previousClub != nil && move.previousClub == career.userClub)
            case .head: return move.role == .head
            case .coordinators: return move.role == .offense || move.role == .defense
            }
        }
        let trees = career.coachingTrees
        let choices = WireCoachFilter.allCases.filter { $0 != .mine || career.userClub != nil }
        List {
            Section {
                WireChips(choices: choices.map { WireChoice(value: $0, title: $0.rawValue) }, selection: $filter)
            }
            ForEach(wireGroups(moves, by: { String($0.element.year) })) { group in
                Section {
                    ForEach(group.rows, id: \.offset) { _, move in
                        HStack(spacing: 6) {
                            CoachHeadshot(coachID: move.person, career: career,
                                          affiliation: career.clubs.indices.contains(move.club) ? career.clubs[move.club].name : "",
                                          height: 32)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: move.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                                Text(verbatim: move.jobTitle).font(.caption).foregroundStyle(Color.secondary)
                                    .lineLimit(1).minimumScaleFactor(0.75)
                            }
                            Spacer(minLength: 4)
                            WireCrest(club: career.clubs.indices.contains(move.club) ? move.club : nil).frame(width: 40)
                            Group {
                                if let source = move.previousClub, source != move.club, career.clubs.indices.contains(source) {
                                    WireCrest(club: source)
                                } else {
                                    Text(verbatim: move.previousClub == move.club ? "Stayed" : "New")
                                        .font(.caption2.weight(.bold)).foregroundStyle(Color.secondary)
                                }
                            }
                            .frame(width: 44)
                            Text(verbatim: move.mentor ?? "–").font(.caption).foregroundStyle(move.mentor == nil ? Color.secondary : Color.primary)
                                .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.trailing)
                                .frame(width: 92, alignment: .trailing)
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: label(move)))
                    }
                } header: {
                    HStack(spacing: 6) {
                        AlmanacLabel(text: group.heading).padding(.leading, 35)
                        Spacer(minLength: 4)
                        AlmanacLabel(text: "Club").frame(width: 40)
                        AlmanacLabel(text: "From").frame(width: 44)
                        AlmanacLabel(text: "Came up under").frame(width: 92, alignment: .trailing)
                    }
                }
            }
            if filter == .all, !trees.isEmpty {
                let most = max(1, trees.first?.hired ?? 1)
                Section {
                    ForEach(trees.prefix(12)) { tree in
                        HStack(spacing: 6) {
                            Text(verbatim: tree.mentor).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                            Spacer(minLength: 4)
                            AlmanacBar(fraction: Double(tree.hired) / Double(most)).frame(width: 64)
                            Group {
                                Text(verbatim: String(tree.hired)).fontWeight(.bold)
                                Text(verbatim: String(tree.headCoaches))
                                Text(verbatim: String(tree.coordinators))
                            }
                            .font(.subheadline).monospacedDigit().frame(width: 40, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "\(tree.mentor), \(tree.hired) hired, \(tree.headCoaches) head coaches, \(tree.coordinators) coordinators"))
                    }
                } header: {
                    HStack(spacing: 6) {
                        AlmanacLabel(text: "Coaching trees")
                        Spacer(minLength: 4)
                        AlmanacLabel(text: "Hired").frame(width: 40, alignment: .trailing)
                        AlmanacLabel(text: "HC").frame(width: 40, alignment: .trailing)
                        AlmanacLabel(text: "Coord").frame(width: 40, alignment: .trailing)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if moves.isEmpty {
                ContentUnavailableView("No coaching hires on file yet", systemImage: "person.2")
            }
        }
    }

    private func label(_ move: CoachAppointment) -> String {
        var parts = [move.name, move.jobTitle]
        if career.clubs.indices.contains(move.club) { parts.append(career.clubs[move.club].name) }
        if let source = move.previousClub, source != move.club, career.clubs.indices.contains(source) {
            parts.append("from \(career.clubs[source].name)")
        }
        if let mentor = move.mentor { parts.append("came up under \(mentor)") }
        return parts.joined(separator: ", ")
    }
}
