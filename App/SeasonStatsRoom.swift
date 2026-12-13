import SwiftUI

struct SeasonStatsRequest: Equatable {
    let career: UUID
    let year, week: Int
    let phase: LeaguePhase?
    let season, club: Int?
    let group: StatGroup?

    init(_ game: Career, season: Int? = nil, club: Int? = nil, group: StatGroup? = nil) {
        career = game.id
        year = game.year
        week = game.week
        phase = game.market?.phase
        self.season = season
        self.club = club
        self.group = group
    }
}

private struct StatSeasonSelection {
    var season: Int?
    private var chooseLatest: Bool
    private var loaded: (request: SeasonStatsRequest, years: [Int])?

    init(startingYear: Int?, careerTotals: Bool = false) {
        season = careerTotals ? nil : startingYear
        chooseLatest = startingYear == nil && !careerTotals
    }

    func years(for request: SeasonStatsRequest) -> [Int]? {
        loaded.flatMap { $0.request == request ? $0.years : nil }
    }

    mutating func show(_ years: [Int], for request: SeasonStatsRequest) {
        if chooseLatest {
            season = years.first ?? request.year
            chooseLatest = false
        }
        loaded = (request, years)
    }
}

private struct StatSeasonMenu: View {
    let game: Career
    let identifier: String
    @Binding var selection: StatSeasonSelection

    var body: some View {
        let request = SeasonStatsRequest(game)
        Group {
            if let years = selection.years(for: request) {
                Picker("Season", selection: $selection.season) {
                    ForEach(years, id: \.self) { year in
                        Text(String(year)).tag(Optional(year))
                    }
                    if let chosen = selection.season, !years.contains(chosen) {
                        Text(String(chosen)).tag(Optional(chosen))
                    }
                    Text("Career totals").tag(Optional<Int>.none)
                }
                .accessibilityIdentifier(identifier)
                .accessibilityValue(Text(verbatim: selection.season.map(String.init) ?? "Career totals"))
            } else {
                ProgressView("Loading seasons…")
            }
        }
        .task(id: request) {
            guard selection.years(for: request) == nil,
                  let years = await LeagueHistoryReader.shared.statYears(in: game),
                  !Task.isCancelled else { return }
            selection.show(years, for: request)
        }
    }
}

struct SeasonStatsOrder: Equatable {
    let request: SeasonStatsRequest
    let column: StatColumn
    let ascending: Bool
}

struct RankedSeasonStats {
    let order: SeasonStatsOrder
    let table: SeasonStatTable
    let rows: [SeasonStatRow]
}

extension LeagueHistoryReader {
    func statYears(in game: Career) -> [Int]? {
        try? game.statSeasons(checkingCancellation: Task.checkCancellation)
    }

    func rankedSeasonStats(in game: Career, order: SeasonStatsOrder,
                           reusing table: SeasonStatTable?) -> RankedSeasonStats? {
        guard !Task.isCancelled, let group = order.request.group else { return nil }
        let table = table ?? (try? game.seasonStatTable(group, season: order.request.season, club: order.request.club,
                                                       checkingCancellation: Task.checkCancellation))
        guard let table, !Task.isCancelled else { return nil }
        return RankedSeasonStats(order: order, table: table,
                                 rows: table.sorted(by: order.column, ascending: order.ascending))
    }

    func seasonLeaders(in game: Career, season: Int?, club: Int?, count: Int = 3) -> [StatLeaderList]? {
        try? game.statLeaders(season: season, club: club, count: count, checkingCancellation: Task.checkCancellation)
    }
}

/// Sortable regular-season stat tables for the league or one club (#452). A stats page, so names stand alone.
struct SeasonStatsRoom: View {
    let game: Career
    @State private var group: StatGroup
    @State private var seasons: StatSeasonSelection
    @State private var club: Int?
    @State private var sort: StatColumn
    @State private var ascending: Bool
    @State private var query = ""
    @State private var loaded: RankedSeasonStats?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(game: Career, startingYear: Int? = nil, careerTotals: Bool = false, club: Int? = nil, group: StatGroup = .passing,
         sort: StatColumn? = nil) {
        self.game = game
        _group = State(initialValue: group)
        _seasons = State(initialValue: StatSeasonSelection(startingYear: startingYear, careerTotals: careerTotals))
        _club = State(initialValue: club)
        let column = sort.flatMap { group.columns.contains($0) ? $0 : nil } ?? group.defaultSort
        _sort = State(initialValue: column)
        _ascending = State(initialValue: column.lowerIsBetter)
    }

    private var showsTable: Bool { typeSize < .xxLarge }
    private var season: Int? { seasons.season }

    var body: some View {
        let ready = seasons.years(for: SeasonStatsRequest(game)) != nil
        let request = SeasonStatsRequest(game, season: season, club: club, group: group)
        let order = ready ? SeasonStatsOrder(request: request, column: sort, ascending: ascending) : nil
        let displayed = loaded.flatMap { $0.order.request == request ? $0 : nil }
        let table = displayed?.table
        let displayedSort = displayed?.order.column ?? sort
        let matching = (displayed?.rows ?? []).enumerated().filter {
            query.isEmpty || $0.element.name.localizedCaseInsensitiveContains(query)
        }
        let columns = StatTableColumns.shown(for: group, sortedBy: displayedSort)
        List {
            Section {
                StatGroupBar(selection: $group)
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                StatSeasonMenu(game: game, identifier: "season-stats-season", selection: $seasons)
                Picker("Clubs", selection: $club) {
                    Text("Whole league").tag(Optional<Int>.none)
                    if let own = game.userClub { Text(game.clubs[own].name).tag(Optional(own)) }
                    ForEach(game.clubs.indices.filter { $0 != game.userClub }.sorted { game.clubs[$0].name < game.clubs[$1].name }, id: \.self) { index in
                        Text(game.clubs[index].name).tag(Optional(index))
                    }
                }
                .accessibilityIdentifier("season-stats-club")
                Picker("Sort by", selection: Binding(get: { sort }, set: { sort = $0; ascending = $0.lowerIsBetter })) {
                    ForEach(group.columns) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("season-stats-sort")
            }
            Section {
                if table == nil {
                    ProgressView("Loading season stats…")
                } else if table?.rows.isEmpty == true {
                    Text("No \(group.label.lowercased()) statistics recorded yet.").foregroundStyle(.secondary)
                } else if matching.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .accessibilityIdentifier("season-stats-no-results")
                }
                ForEach(matching, id: \.element.id) { index, row in
                    let rank = index + 1
                    let qualified = !displayedSort.isRate || table?.qualifies(row) == true
                    NavigationLink {
                        SeasonStatLineRoom(game: game, row: row, season: season, club: club, lead: group)
                    } label: {
                        StatTableRow(rank: qualified ? String(rank) : "", title: row.name,
                                     subtitle: subtitle(for: row), line: row.line, columns: columns,
                                     sort: displayedSort, showsTable: showsTable, face: game.face(for: row), file: .player(row.id))
                    }
                    .accessibilityIdentifier("season-stats-row-\(row.id)")
                }
            } header: {
                if showsTable, table?.rows.isEmpty == false {
                    StatTableHeader(columns: columns, sort: $sort, ascending: $ascending, leading: "Player")
                }
            } footer: {
                if let table { footer(table, sortedBy: displayedSort) }
            }
        }
        .listStyle(.plain)
        .navigationTitle(club.map { game.clubs[$0].name + " stats" } ?? "Season stats").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find a player")
        .task(id: order) {
            guard let order, loaded?.order != order,
                  let ranked = await LeagueHistoryReader.shared.rankedSeasonStats(in: game, order: order, reusing: table),
                  !Task.isCancelled else { return }
            loaded = ranked
        }
        .onChange(of: group) { _, next in
            sort = next.defaultSort
            ascending = false
        }
    }

    private func subtitle(for row: SeasonStatRow) -> String {
        let clubs = row.clubs.filter { game.clubs.indices.contains($0) }.map { game.clubs[$0].name }
        return ([row.position?.rawValue] + [clubs.isEmpty ? nil : clubs.joined(separator: ", ")]).compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private func footer(_ table: SeasonStatTable, sortedBy sort: StatColumn) -> some View {
        let scope = season.map { "\(String($0)) regular season" } ?? "Regular seasons on file"
        let count = "\(table.rows.count) \(table.rows.count == 1 ? "player" : "players")"
        if sort.isRate, let qualifier = table.qualifier {
            Text("\(scope) · \(count). \(sort.title) ranks players with at least \(qualifier.minimum) \(qualifier.column.title.lowercased()) first; the rest follow unranked.")
        } else {
            Text("\(scope) · \(count). Tap a column to sort; tap it again to reverse.")
        }
    }
}

/// The stat groups as a row of buttons, so every group stays one tap away.
struct StatGroupBar: View {
    @Binding var selection: StatGroup

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(StatGroup.allCases) { group in
                    let selected = group == selection
                    Button { selection = group } label: {
                        Text(group.label)
                            .font(.subheadline.weight(selected ? .semibold : .regular))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .foregroundStyle(selected ? Palette.prominentLabel : Color.primary)
                            .background(Capsule().fill(selected ? Color.accentColor : Color(uiColor: .tertiarySystemFill)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("stat-group-\(group.rawValue)")
                }
            }
        }
    }
}

enum StatTableColumns {
    /// The group's table columns, with the sorted column swapped in for the last one when it is not already shown.
    static func shown(for group: StatGroup, sortedBy sort: StatColumn) -> [StatColumn] {
        var columns = group.tableColumns
        if !columns.contains(sort), group.columns.contains(sort) { columns[columns.count - 1] = sort }
        return columns
    }
}

/// Column headers that sort the table when tapped. Tapping the sorted column reverses it.
struct StatTableHeader: View {
    let columns: [StatColumn]
    @Binding var sort: StatColumn
    @Binding var ascending: Bool
    let leading: String
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 44

    var body: some View {
        HStack(spacing: 4) {
            Text(leading).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            ForEach(columns) { column in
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
                    .frame(width: columnWidth, alignment: .trailing)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(sorted ? Color.primary : Color.secondary)
                .fontWeight(sorted ? .bold : .regular)
                .accessibilityLabel(Text("Sort by \(column.title)"))
                .accessibilityValue(Text(sorted ? (ascending ? "Sorted lowest first" : "Sorted highest first") : ""))
                .accessibilityAddTraits(sorted ? .isSelected : [])
                .accessibilityIdentifier("stat-sort-\(column.rawValue)")
            }
        }
        .font(.caption)
        .textCase(nil)
        .padding(.trailing, 18) // Lines the headers up over the values, clear of the rows' chevrons.
    }
}

/// One line of a stat table: rank and name on the left, the shown columns on the right. At the largest text
/// sizes the values wrap below the name with their labels.
struct StatTableRow: View {
    let rank: String
    let title: String
    let subtitle: String
    let line: PlayerLine
    let columns: [StatColumn]
    let sort: StatColumn
    let showsTable: Bool
    /// The player's face beside his name. Season rows on one player's own table leave it out.
    var face: PlayerFace? = nil
    /// Whose file the name opens, where the row around it opens something else (#500).
    var file: PlayerFileTarget? = nil
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .caption) private var rankWidth: CGFloat = 22

    var body: some View {
        Group {
            if showsTable {
                HStack(spacing: 4) {
                    Text(rank).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: rankWidth, alignment: .leading)
                    face
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.85)
                            .opensPlayerFile(file)
                        if !subtitle.isEmpty {
                            Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(columns) { column in
                        Text(column.text(line))
                            .font(.caption.weight(column == sort ? .bold : .regular)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(width: columnWidth, alignment: .trailing)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    face
                    VStack(alignment: .leading, spacing: 3) {
                        Text(rank.isEmpty ? title : "\(rank). \(title)").font(.headline).opensPlayerFile(file)
                        if !subtitle.isEmpty { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
                        Text(columns.map { "\($0.short) \($0.text(line))" }.joined(separator: "\u{00A0}· "))
                            .font(.subheadline)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text([rank.isEmpty ? nil : "\(rank).", title, subtitle.isEmpty ? nil : subtitle].compactMap { $0 }.joined(separator: " ")))
        .accessibilityValue(Text(columns.map { "\($0.title) \(spoken($0))" }.joined(separator: ", ")))
    }

    private func spoken(_ column: StatColumn) -> String {
        column.value(line) == nil ? "not recorded" : column.text(line)
    }
}

/// A player's full line for the season and scope he was opened from, with every group he filed.
struct SeasonStatLineRoom: View {
    let game: Career
    let row: SeasonStatRow
    let season: Int?
    let club: Int?
    let lead: StatGroup

    var body: some View {
        let groups = [lead] + StatGroup.groups(for: row.position, lines: [row.line]).filter { $0 != lead }
        List {
            Section {
                SheetFact(label: "Season", value: season.map { "\(String($0)) regular season" } ?? "Career totals")
                let clubs = row.clubs.filter { game.clubs.indices.contains($0) }.map { game.clubs[$0].name }
                if !clubs.isEmpty {
                    let label: String = club == nil ? (clubs.count == 1 ? "Club" : "Clubs") : "Games for"
                    SheetFact(label: label, value: clubs.joined(separator: ", "))
                }
                if let position = row.position { SheetFact(label: "Position", value: position.rawValue) }
                SheetFact(label: "Snaps", value: row.line.snaps.formatted())
            }
            ForEach(groups) { group in
                Section(group.label) {
                    ForEach(group.columns) { column in
                        SheetFact(label: column.title, value: column.text(row.line))
                            .accessibilityValue(Text(column.value(row.line) == nil ? "Not recorded" : column.text(row.line)))
                    }
                }
            }
            Section {
                NavigationLink("Stats by season") {
                    PlayerSeasonStatsRoom(game: game, playerID: row.id, name: row.name, position: row.position, athlete: row.athlete)
                }
                .accessibilityIdentifier("season-stats-by-season")
                if let season, let athlete = row.athlete {
                    NavigationLink("Game log") {
                        PlayerGameLogRoom(game: game, source: .athlete(athlete, season: season))
                    }
                    .accessibilityIdentifier("season-stats-game-log")
                }
                // His card while he is on file, his career sheet when only his record is (#500).
                NavigationLink("Player file") { PlayerFileRoom(target: row.athlete.map { PlayerFileTarget.athlete($0) } ?? .player(row.id)) }
                    .accessibilityIdentifier("season-stats-player-file")
            }
        }
        .navigationTitle(row.name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PlayerSeasonTableRequest: Equatable {
    let career: UUID
    let year, week, completedSeasons, player: Int
    let phase: LeaguePhase?
    let position: Position?
    let currentLine: PlayerLine?

    init(_ game: Career, player: Int, position: Position?) {
        career = game.id
        year = game.year
        week = game.week
        completedSeasons = game.history.count
        phase = game.market?.phase
        self.player = player
        self.position = position
        currentLine = game.statistics[player]
    }
}

private struct PlayerSeasonTable {
    let seasons: [PlayerStatSeason]
    let groups: [StatGroup]
    let total: PlayerLine?
}

private extension LeagueHistoryReader {
    func playerSeasonTable(in game: Career, player: Int, position: Position?) -> PlayerSeasonTable? {
        guard !Task.isCancelled else { return nil }
        let seasons = game.playerStatSeasons(player)
        guard !Task.isCancelled else { return nil }
        return PlayerSeasonTable(seasons: seasons, groups: StatGroup.groups(for: position, lines: seasons.map(\.line)),
                                 total: seasons.count > 1 ? PlayerStatSeason.total(seasons) : nil)
    }
}

/// One player's regular seasons side by side, with a career total, one stat group at a time.
struct PlayerSeasonStatsRoom: View {
    let game: Career
    let playerID: Int
    let name: String
    let position: Position?
    let athlete: Athlete?

    var body: some View {
        List {
            PlayerSeasonStatsSection(game: game, playerID: playerID, name: name, position: position, athlete: athlete,
                                     showsEmptyState: true)
        }
        .navigationTitle(name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The rows of a player's season table, for any List: a group picker when he filed more than one group, then a
/// section with one row per season (newest first, each opening its game log) and a career total. Shows nothing
/// for a player with no regular-season statistics.
struct PlayerSeasonStatsSection: View {
    let game: Career
    let playerID: Int
    let name: String
    let position: Position?
    let athlete: Athlete?
    var showsEmptyState = false
    @State private var group: StatGroup?
    @State private var loaded: (request: PlayerSeasonTableRequest, table: PlayerSeasonTable)?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let request = PlayerSeasonTableRequest(game, player: playerID, position: position)
        if let loaded, loaded.request == request {
            if loaded.table.seasons.isEmpty && showsEmptyState {
                ContentUnavailableView("No regular-season statistics", systemImage: "chart.bar")
            } else {
                table(loaded.table)
            }
        } else {
            ProgressView("Loading season statistics…")
                .task(id: request) {
                    guard let result = await LeagueHistoryReader.shared.playerSeasonTable(in: game, player: request.player,
                                                                                        position: request.position),
                          !Task.isCancelled else { return }
                    loaded = (request, result)
                }
        }
    }

    @ViewBuilder private func table(_ contents: PlayerSeasonTable) -> some View {
        let seasons = contents.seasons
        let groups = contents.groups
        if let shown = group.flatMap({ groups.contains($0) ? $0 : nil }) ?? groups.first {
            let columns = shown.tableColumns
            if groups.count > 1 {
                Picker("Statistics", selection: Binding(get: { shown }, set: { group = $0 })) {
                    ForEach(groups) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("player-stats-group")
            }
            Section {
                ForEach(seasons.reversed()) { season in
                    let clubs = season.clubs.filter { game.clubs.indices.contains($0) }.map { game.clubs[$0].name }.joined(separator: ", ")
                    let row = StatTableRow(rank: "", title: String(season.year), subtitle: clubs, line: season.line,
                                           columns: columns, sort: columns[0], showsTable: typeSize < .xxLarge)
                    if let athlete {
                        NavigationLink {
                            PlayerGameLogRoom(game: game, source: .athlete(athlete, season: season.year))
                        } label: { row }
                        .accessibilityIdentifier("player-stat-season-\(season.year)")
                    } else {
                        row.accessibilityIdentifier("player-stat-season-\(season.year)")
                    }
                }
                if let total = contents.total {
                    StatTableRow(rank: "", title: "Career", subtitle: "\(seasons.count) seasons", line: total,
                                 columns: columns, sort: columns[0], showsTable: typeSize < .xxLarge)
                        .accessibilityIdentifier("player-stat-career")
                }
            } header: {
                if typeSize < .xxLarge {
                    StatTableColumnLabels(columns: columns, leading: "Season")
                }
            } footer: {
                Text(athlete == nil ? "Regular season." : "Regular season. Tap a season for its game log.")
            }
        }
    }
}

/// Fixed column labels for a table that does not sort.
private struct StatTableColumnLabels: View {
    let columns: [StatColumn]
    let leading: String
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 44

    var body: some View {
        HStack(spacing: 4) {
            Text(leading).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(columns) { column in
                Text(column.short).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: columnWidth, alignment: .trailing)
                    .accessibilityLabel(Text(column.title))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .textCase(nil)
        .padding(.trailing, 18)
        .accessibilityElement(children: .ignore)
    }
}

/// The top three in each leader category, for the league or one club, with a switch between the two (#452).
struct StatLeadersRoom: View {
    let game: Career
    /// The club the Team side shows: the GM's club unless the page was opened from another club.
    let teamClub: Int?
    @State private var teamSide: Bool
    @State private var seasons: StatSeasonSelection
    @State private var loaded: (request: SeasonStatsRequest, rows: [StatLeaderList])?

    init(game: Career, club: Int? = nil, showsTeam: Bool = false, startingYear: Int? = nil) {
        self.game = game
        teamClub = club ?? game.userClub
        _teamSide = State(initialValue: showsTeam && (club ?? game.userClub) != nil)
        _seasons = State(initialValue: StatSeasonSelection(startingYear: startingYear))
    }

    var body: some View {
        let scope = teamSide ? teamClub : nil
        let ready = seasons.years(for: SeasonStatsRequest(game)) != nil
        let season = seasons.season
        let request = ready ? SeasonStatsRequest(game, season: season, club: scope) : nil
        let leaders = loaded.flatMap { $0.request == request ? $0.rows : nil }
        List {
            Section {
                if let teamClub {
                    Picker("Leaders", selection: $teamSide) {
                        Text("League").tag(false)
                        Text(teamClub == game.userClub ? "My team" : game.clubs[teamClub].name).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("leaders-scope")
                }
                StatSeasonMenu(game: game, identifier: "leaders-season", selection: $seasons)
                NavigationLink(scope == nil ? "Full league stats" : "Full team stats") {
                    SeasonStatsRoom(game: game, startingYear: season, careerTotals: season == nil, club: scope)
                }
                .accessibilityIdentifier("leaders-full-stats")
                .disabled(!ready)
            }
            if leaders == nil {
                ProgressView("Loading leaders…")
            } else if leaders?.isEmpty == true {
                Text("No statistics recorded yet.").foregroundStyle(.secondary)
            }
            ForEach(leaders ?? []) { entry in
                Section {
                    ForEach(Array(entry.rows.enumerated()), id: \.element.id) { index, row in
                        NavigationLink {
                            SeasonStatLineRoom(game: game, row: row, season: season, club: scope, lead: entry.category.group)
                        } label: {
                            HStack(spacing: 12) {
                                game.face(for: row)
                                LabeledContent {
                                    Text(entry.category.column.text(row.line)).monospacedDigit()
                                        .font(index == 0 ? .body.weight(.semibold) : .body)
                                } label: {
                                    let detail = subtitle(for: row, team: scope != nil)
                                    Text("\(index + 1). \(row.name)").opensPlayerFile(.player(row.id))
                                    if !detail.isEmpty { Text(detail) }
                                }
                            }
                        }
                        .accessibilityIdentifier("leader-\(entry.category.id)-\(row.id)")
                    }
                    NavigationLink("All \(entry.category.group.label.lowercased())") {
                        SeasonStatsRoom(game: game, startingYear: season, careerTotals: season == nil, club: scope,
                                        group: entry.category.group, sort: entry.category.column)
                    }
                    .foregroundStyle(Color.accentColor)
                } header: {
                    Text(entry.category.title)
                }
            }
            if scope == nil {
                Section {
                    NavigationLink("Top 50 by statistic") { LeagueLeaders(game: game, startingYear: season) }
                        .disabled(!ready)
                }
            }
        }
        .task(id: request) {
            guard let request, loaded?.request != request,
                  let rows = await LeagueHistoryReader.shared.seasonLeaders(in: game, season: request.season, club: request.club),
                  !Task.isCancelled else { return }
            loaded = (request, rows)
        }
        .navigationTitle(scope.map { $0 == game.userClub ? "Team leaders" : game.clubs[$0].name + " leaders" } ?? "League leaders").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }

    private func subtitle(for row: SeasonStatRow, team: Bool) -> String {
        let clubs = team ? [] : row.clubs.filter { game.clubs.indices.contains($0) }.map { game.clubs[$0].name }
        return ([row.position?.rawValue] + [clubs.isEmpty ? nil : clubs.joined(separator: ", ")]).compactMap { $0 }.joined(separator: " · ")
    }
}

extension Career {
    /// A stat row's face, dressed in the colors of the club he last played for in that line.
    func face(for row: SeasonStatRow) -> PlayerFace {
        let club = row.clubs.last.flatMap { clubs.indices.contains($0) ? clubs[$0].name : nil }
        return PlayerFace(career: id, playerID: row.id, affiliation: club ?? "Free agent")
    }
}
