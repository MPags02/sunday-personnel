import SwiftUI

private struct LeagueLeaderRequest: Equatable {
    let career: UUID
    let currentYear, week: Int
    let phase: LeaguePhase?
    let season: Int?
    let stat: LeaderStat
}

/// Serialize archive reads so a quick series of filter changes doesn't load several seasons at once.
private actor LeagueLeaderReader {
    func rows(in game: Career, season: Int?, stat: LeaderStat) -> [LeagueLeader]? {
        guard !Task.isCancelled else { return nil }
        return game.leagueLeaders(in: season, for: stat)
    }
}

struct LeagueLeaders: View {
    private static let reader = LeagueLeaderReader()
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
                            List {
                                LabeledContent(stat.label, value: row.total.formatted())
                                    .accessibilityIdentifier("league-leader-total")
                                NavigationLink("Games") {
                                    let games = game.leaderGames(for: row.id, season: season, stat: stat)
                                    PlayerGameLogRoom(game: game, playerID: row.id, name: row.name, rows: games,
                                        heading: "\(stat.label) · \(row.total.formatted()) total", stat: stat,
                                        coverage: game.leaderGameCoverage(for: row, season: season, games: games))
                                }
                                if let athlete = row.athlete {
                                    NavigationLink("Player file") {
                                        AthleteCard(athlete: athlete, line: game.statistics[row.id])
                                    }
                                }
                                if stat == .receiving {
                                    let alignment = game.receivingAlignmentRows(for: row.id, season: season)
                                    if !alignment.isEmpty {
                                        DisclosureGroup("Receiving alignment") { ForEach(alignment, id: \.self) { Text($0) } }
                                    }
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
                            }.navigationTitle(row.name).navigationBarTitleDisplayMode(.inline)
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
            guard let rows = await Self.reader.rows(in: game, season: request.season, stat: request.stat),
                  !Task.isCancelled else { return }
            loaded = (request, rows)
        }
    }
}

struct PlayerGameLogRoom: View {
    let game: Career
    let playerID: Int
    let name: String
    let rows: [LeaderGameLine]
    let heading: String
    let stat: LeaderStat?
    let coverage: String?

    var body: some View {
        List {
            Section {
                if rows.isEmpty { Text("No individual games on file.").foregroundStyle(.secondary) }
                ForEach(rows) { row in
                    let label = VStack(alignment: .leading, spacing: 3) {
                        Text("\(String(row.year)) · \(Career.weekName(row.week))").font(.caption).foregroundStyle(.secondary)
                        Text(row.resultLabel(in: game))
                        Text(row.valueLabel(for: stat)).bold()
                    }
                    if let entry = game.filmArchive?.first(where: { $0.id == row.id && $0.gameBook != nil }) {
                        NavigationLink {
                            if let book = entry.gameBook?.read(),
                               let individual = (row.club == row.home ? book.home : book.away).first(where: { $0.id == playerID }) {
                                ArchivedPlayerGameRoom(game: game, entry: entry, book: book, player: individual, away: row.club == row.away)
                            } else {
                                ContentUnavailableView("Box score unavailable", systemImage: "list.bullet")
                            }
                        } label: { label }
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
                    }
                }
            } header: {
                Text(heading)
            } footer: {
                if !rows.isEmpty, let coverage { Text(coverage) }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
