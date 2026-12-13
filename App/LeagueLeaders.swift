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
            return .init(game: game, source: source, rows: rows, heading: "\(stat.label) · \(leader.total.formatted()) total",
                         coverage: game.leaderGameCoverage(for: leader, season: season, games: rows))
        case let .athlete(athlete, season):
            guard let rows = try? game.appearances(for: athlete, season: season,
                                                   checkingCancellation: Task.checkCancellation),
                  !Task.isCancelled else { return nil }
            return .init(game: game, source: source, rows: rows, heading: game.playerGameLogHeading(for: athlete.id, season: season),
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
                            // The almanac's player row, so the top 50 reads like the other leader tables (#529).
                            let club = row.contributions.last.flatMap { $0.club }
                                .flatMap { game.clubs.indices.contains($0) ? $0 : nil }
                            AlmanacPlayerRow(game: game, player: row.id, club: club, lead: String(row.rank), name: row.name,
                                             detail: club.map { game.clubs[$0].name } ?? "Free agent", file: .player(row.id)) {
                                Text(verbatim: row.total.formatted()).font(.subheadline.weight(.bold)).monospacedDigit()
                                    .foregroundStyle(Color.primary)
                            }
                        }.accessibilityIdentifier("league-leader-\(row.id)")
                    }
                } else {
                    ProgressView("Loading league leaders…")
                }
            }
        }
        .navigationTitle("League leaders").playerFiles()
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
            // His card while he is on file, his career sheet when only his record is (#500).
            NavigationLink("Player file") { PlayerFileRoom(target: row.athlete.map { PlayerFileTarget.athlete($0) } ?? .player(row.id)) }
                .accessibilityIdentifier("league-leader-player-file")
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
        .navigationTitle(row.name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .task(id: stat == .receiving ? request : nil) {
            guard stat == .receiving, loadedAlignment?.request != request,
                  let periods = await LeagueHistoryReader.shared.receivingAlignment(in: game, player: request.player),
                  !Task.isCancelled else { return }
            loadedAlignment = (request, periods)
        }
    }
}
