import SwiftUI

private struct LeagueLeaderRequest: Equatable {
    let career: UUID
    let currentYear, week: Int
    let phase: LeaguePhase?
    let season: Int?
    let stat: LeaderStat
}

struct ReceivingAlignmentRequest: Equatable {
    let career: UUID
    let year, week, completedSeasons, player: Int
    let phase: LeaguePhase?
    let liveLine: PlayerLine?

    init(_ game: Career, player: Int) {
        career = game.id
        year = game.year
        week = game.week
        completedSeasons = game.history.count
        self.player = player
        phase = game.market?.phase
        liveLine = game.statistics[player]
    }
}

/// Serialize archive reads so a quick series of filter changes doesn't load several seasons at once.
actor LeagueHistoryReader {
    static let shared = LeagueHistoryReader()

    func rows(in game: Career, season: Int?, stat: LeaderStat) -> [LeagueLeader]? {
        try? game.leagueLeaders(in: season, for: stat, checkingCancellation: Task.checkCancellation)
    }

    func headlines(in career: Career) -> [LeagueHeadline]? {
        try? career.leagueFeed(checkingCancellation: Task.checkCancellation)
    }

    func receivingAlignment(in game: Career, player: Int) -> [ReceivingAlignmentPeriod]? {
        guard !Task.isCancelled else { return nil }
        let periods = game.receivingAlignmentFile(for: player)
        return Task.isCancelled ? nil : periods
    }

    func games(for source: PlayerGameLogRoom.Source, in game: Career) -> PlayerGameLogRoom.Contents? {
        switch source {
        case let .leader(leader, season, stat):
            guard let rows = try? game.leaderGames(for: leader.id, season: season, stat: stat,
                                                   checkingCancellation: Task.checkCancellation),
                  !Task.isCancelled else { return nil }
            return .init(game: game, rows: rows, heading: "\(stat.label) · \(leader.total.formatted()) total",
                         coverage: game.leaderGameCoverage(for: leader, season: season, games: rows))
        case let .athlete(athlete, season):
            guard let rows = try? game.appearances(for: athlete, season: season,
                                                   checkingCancellation: Task.checkCancellation),
                  !Task.isCancelled else { return nil }
            return .init(game: game, rows: rows, heading: game.playerGameLogHeading(for: athlete.id, season: season),
                         coverage: game.gameLogCoverage(years: [season], games: rows))
        }
    }
}

struct LeagueLeaders: View {
    let game: Career
    @State private var stat: LeaderStat = .passing
    @State private var season: Int?
    @State private var query = ""
    @State private var loaded: (request: LeagueLeaderRequest, rows: [LeagueLeader])?

    init(game: Career, startingYear: Int? = nil) {
        self.game = game
        _season = State(initialValue: startingYear ?? game.year)
    }

    var body: some View {
        let request = LeagueLeaderRequest(career: game.id, currentYear: game.year, week: game.week,
                                          phase: game.market?.phase, season: season, stat: stat)
        List {
            Picker("Season", selection: $season) {
                Text("Career totals").tag(Optional<Int>.none)
                ForEach(Array(Set(game.history.map(\.year) + [game.year])).sorted(by: >), id: \.self) { year in
                    Text(String(year)).tag(Optional(year))
                }
            }
            .accessibilityIdentifier("league-leader-season")
            Picker("Statistic", selection: $stat) {
                ForEach(LeaderStat.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .accessibilityIdentifier("leader-statistic")
            Section("Regular season") {
                if let loaded, loaded.request == request {
                    let rows = loaded.rows
                    let matching = query.isEmpty ? rows : rows.filter { $0.name.localizedCaseInsensitiveContains(query) }
                    if rows.isEmpty {
                        Text("No qualifying plays yet.").foregroundStyle(.secondary)
                    } else if matching.isEmpty {
                        ContentUnavailableView.search(text: query).accessibilityIdentifier("leaders-no-results")
                    }
                    ForEach(matching) { row in
                        NavigationLink {
                            LeagueLeaderDetail(game: game, row: row, season: season, stat: stat)
                        } label: {
                            LabeledContent("\(row.rank). \(row.name)", value: row.total.formatted())
                        }.accessibilityIdentifier("league-leader-\(row.id)")
                    }
                } else {
                    ProgressView("Loading league leaders…")
                }
            }
        }
        .navigationTitle("League leaders")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find a leader")
        .task(id: request) {
            guard let rows = await LeagueHistoryReader.shared.rows(in: game, season: request.season, stat: request.stat),
                  !Task.isCancelled else { return }
            loaded = (request, rows)
        }
    }
}

private struct LeagueLeaderDetail: View {
    let game: Career
    let row: LeagueLeader
    let season: Int?
    let stat: LeaderStat
    @State private var loadedAlignment: (request: ReceivingAlignmentRequest, periods: [ReceivingAlignmentPeriod])?

    var body: some View {
        let request = ReceivingAlignmentRequest(game, player: row.id)
        let periods = loadedAlignment?.request == request ? loadedAlignment?.periods : nil
        let selectedPeriod = season == nil ? periods?.first : periods?.first { $0.year == season }
        List {
            LabeledContent(stat.label, value: row.total.formatted())
                .accessibilityIdentifier("league-leader-total")
            NavigationLink("Games") {
                PlayerGameLogRoom(game: game, source: .leader(row, season: season, stat: stat))
            }
            if let athlete = row.athlete {
                NavigationLink("Player file") { AthleteCard(athlete: athlete, line: game.statistics[row.id]) }
            }
            if stat == .receiving, let alignment = selectedPeriod?.rows, !alignment.isEmpty {
                DisclosureGroup("Receiving alignment") { ForEach(alignment, id: \.self) { Text($0) } }
            }
            Section("By season and club") {
                ForEach(Array(row.contributions.enumerated()), id: \.offset) { _, part in
                    let name = part.club.flatMap { game.clubs.indices.contains($0) ? game.clubs[$0].name : nil }
                    LabeledContent {
                        Text(part.total.formatted())
                    } label: {
                        Text(name ?? "Club unrecorded")
                        Text(String(part.year))
                    }
                }
            }
        }
        .navigationTitle(row.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: stat == .receiving ? request : nil) {
            guard stat == .receiving, loadedAlignment?.request != request,
                  let periods = await LeagueHistoryReader.shared.receivingAlignment(in: game, player: request.player),
                  !Task.isCancelled else { return }
            loadedAlignment = (request, periods)
        }
    }
}

struct PlayerGameLogRoom: View {
    enum Source {
        case leader(LeagueLeader, season: Int?, stat: LeaderStat)
        case athlete(Athlete, season: Int)

        var person: (id: Int, name: String) {
            switch self {
            case let .leader(leader, _, _): (leader.id, leader.name)
            case let .athlete(athlete, _): (athlete.id, athlete.name)
            }
        }

        var selection: (season: Int?, stat: LeaderStat?) {
            switch self {
            case let .leader(_, season, stat): (season, stat)
            case let .athlete(_, season): (season, nil)
            }
        }
    }

    struct Contents {
        let rows: [LeaderGameLine]
        let heading: String
        let coverage: String?
        let film: [Int: FilmEntry]

        init(game: Career, rows: [LeaderGameLine], heading: String, coverage: String?) {
            self.rows = rows
            self.heading = heading
            self.coverage = coverage
            let ids = Set(rows.map(\.id))
            var film: [Int: FilmEntry] = [:]
            for entry in game.filmArchive ?? [] where ids.contains(entry.id) && entry.gameBook != nil {
                if film[entry.id] == nil { film[entry.id] = entry }
            }
            self.film = film
        }
    }

    private struct Request: Equatable {
        let career: UUID
        let year, week: Int
        let phase: LeaguePhase?
        let player: Int
        let season: Int?
        let stat: LeaderStat?
    }

    let game: Career
    let source: Source
    @State private var loaded: (Request, Contents)?

    var body: some View {
        let person = source.person
        let selection = source.selection
        let request = Request(career: game.id, year: game.year, week: game.week, phase: game.market?.phase,
                              player: person.id, season: selection.season, stat: selection.stat)
        Group {
            if let loaded, loaded.0 == request {
                log(loaded.1, playerID: person.id, name: person.name, stat: selection.stat)
            } else {
                ProgressView("Loading game log…")
            }
        }
        .navigationTitle(person.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: request) {
            guard loaded?.0 != request,
                  let contents = await LeagueHistoryReader.shared.games(for: source, in: game),
                  !Task.isCancelled else { return }
            loaded = (request, contents)
        }
    }

    private func log(_ contents: Contents, playerID: Int, name: String, stat: LeaderStat?) -> some View {
        // One table per season (#487): a row per game, a column per stat, and a totals row.
        let position: Position? = {
            switch source {
            case let .leader(leader, _, _): return leader.athlete?.position
            case let .athlete(athlete, _): return athlete.position
            }
        }()
        let columns = GameLogFigure.columns(for: position, stat: stat, games: contents.rows)
        let marked = stat.flatMap(GameLogFigure.init)
        let years = Array(Set(contents.rows.map(\.year))).sorted(by: >)
        return List {
            if contents.rows.isEmpty {
                Section {
                    Text("No individual games on file.").foregroundStyle(.secondary)
                } header: { Text(contents.heading) }
            }
            ForEach(Array(years.enumerated()), id: \.element) { index, year in
                let games = contents.rows.filter { $0.year == year }
                Section {
                    GameLogHeader(columns: columns, marked: marked)
                    seasonRows(games, contents: contents, columns: columns, marked: marked,
                               playerID: playerID, name: name, stat: stat)
                    GameLogTotals(games: games, columns: columns, marked: marked)
                } header: {
                    Text(verbatim: index == 0 ? contents.heading : String(year))
                } footer: {
                    if index == years.count - 1, let coverage = contents.coverage { Text(coverage) }
                }
            }
        }
    }

    @ViewBuilder
    private func seasonRows(_ games: [LeaderGameLine], contents: Contents, columns: [GameLogFigure], marked: GameLogFigure?,
                            playerID: Int, name: String, stat: LeaderStat?) -> some View {
                ForEach(games) { row in
                    let label = GameLogRow(game: game, line: row, columns: columns, marked: marked)
                    if let entry = contents.film[row.id], let saved = entry.gameBook {
                        NavigationLink {
                            ArchivedBoxDestination(game: game, entry: entry, saved: saved,
                                                   selection: .player(id: playerID, away: row.club == row.away))
                        } label: { label }
                        .accessibilityIdentifier("player-game-log-entry-\(row.id)")
                        .listRowInsets(GameLogLayout.insets)
                    } else {
                        NavigationLink {
                            List {
                                Section {
                                    Text(game.clubs[row.club].name)
                                    Text(row.resultLabel(in: game))
                                } header: { Text("\(String(row.year)) · \(Career.weekName(row.week))") }
                                Section {
                                    ForEach(Array(row.gameFacts(for: stat).enumerated()), id: \.offset) { _, fact in
                                        LabeledContent(fact.label, value: fact.value)
                                    }
                                }
                            }.navigationTitle(name).navigationBarTitleDisplayMode(.inline)
                        } label: { label }
                        .accessibilityIdentifier("player-game-log-entry-\(row.id)")
                        .listRowInsets(GameLogLayout.insets)
                    }
                }
    }
}
