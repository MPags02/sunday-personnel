import SwiftUI

/// A player's games as one table (#492): a row per game with a column per stat and a totals row, for a
/// regular season or for the playoffs. The table pieces are the shared ones in GameLogTable.swift (#487).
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

        var athlete: Athlete? {
            switch self {
            case let .leader(leader, _, _): leader.athlete
            case let .athlete(athlete, _): athlete
            }
        }
    }

    struct Contents {
        let rows: [LeaderGameLine]
        let heading: String
        let coverage: String?
        let film: [Int: FilmEntry]
        let columns: [GameLogFigure]
        let totals: [GameLogFigure: Double]

        init(game: Career, source: Source, rows: [LeaderGameLine], heading: String, coverage: String?) {
            self.rows = rows
            self.heading = heading
            self.coverage = coverage
            let columns = GameLogFigure.columns(for: source.athlete?.position, stat: source.selection.stat, games: rows)
            self.columns = columns
            totals = Dictionary(uniqueKeysWithValues: columns.compactMap { column in rows.total(column).map { (column, $0) } })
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

    private struct PlayoffRequest: Equatable {
        let career: UUID
        let year, week, completedSeasons, player: Int
    }

    private struct IdentityRequest: Equatable {
        let career: UUID
        let year, week, completedSeasons: Int
        let phase: LeaguePhase?
        let observer: Int?
        let athlete: Athlete

        init(_ game: Career, athlete: Athlete) {
            career = game.id
            year = game.year
            week = game.week
            completedSeasons = game.history.count
            phase = game.market?.phase
            observer = game.userClub
            self.athlete = athlete
        }
    }

    private struct SeasonMenuRequest: Equatable {
        let career: UUID
        let year, completedSeasons, player, opened: Int
        let hasCurrentStats: Bool
    }

    let game: Career
    let source: Source
    @State private var playoffs: Bool
    /// The season picked on this screen, for a player opened by season.
    @State private var pickedSeason: Int?
    /// The playoff year shown, or every playoff game of his career.
    @State private var playoffSeason: Int?
    @State private var loaded: (Request, Contents)?
    @State private var loadedIdentity: (request: IdentityRequest, person: BroadcastPerson)?
    @State private var loadedPlayoffs: (request: PlayoffRequest, record: PlayerPlayoffRecord)?
    @State private var loadedSeasons: (request: SeasonMenuRequest, years: [Int])?

    init(game: Career, source: Source, playoffs: Bool = false) {
        self.game = game
        self.source = source
        _playoffs = State(initialValue: playoffs)
    }

    /// The source with the season picked here in place of the one the screen opened on.
    private var shown: Source {
        if case let .athlete(athlete, season) = source { return .athlete(athlete, season: pickedSeason ?? season) }
        return source
    }

    var body: some View {
        let person = source.person
        let selection = shown.selection
        let request = Request(career: game.id, year: game.year, week: game.week, phase: game.market?.phase,
                              player: person.id, season: selection.season, stat: selection.stat)
        let playoffRequest = PlayoffRequest(career: game.id, year: game.year, week: game.week,
                                            completedSeasons: game.history.count, player: person.id)
        let identityRequest = source.athlete.map { IdentityRequest(game, athlete: $0) }
        let preparedPerson = loadedIdentity.flatMap { $0.request == identityRequest ? $0.person : nil }
        List {
            Section {
                identity(preparedPerson)
                Picker("Games", selection: $playoffs) {
                    Text("Regular season").tag(false)
                    Text("Playoffs").tag(true)
                }
                .pickerStyle(.segmented).accessibilityIdentifier("game-log-period")
                if playoffs {
                    Picker("Period", selection: $playoffSeason) {
                        Text("Career playoffs").tag(Optional<Int>.none)
                        ForEach(game.playedPlayoffYears, id: \.self) { year in
                            Text(String(year)).tag(Optional(year))
                        }
                    }
                    .accessibilityIdentifier("player-playoff-period")
                } else if case let .athlete(athlete, opened) = source {
                    let menu = SeasonMenuRequest(career: game.id, year: game.year,
                                                 completedSeasons: game.history.count, player: athlete.id,
                                                 opened: opened, hasCurrentStats: game.statistics[athlete.id] != nil)
                    let years = loadedSeasons?.request == menu ? loadedSeasons?.years : nil
                    Picker("Season", selection: Binding(get: { pickedSeason ?? opened }, set: { pickedSeason = $0 })) {
                        ForEach(years ?? [pickedSeason ?? opened], id: \.self) { year in Text(String(year)).tag(year) }
                    }
                    .accessibilityIdentifier("game-log-season")
                    .disabled(years == nil)
                    .task(id: menu) {
                        guard loadedSeasons?.request != menu,
                              let choices = await LeagueHistoryReader.shared.gameLogYears(in: game, player: menu.player,
                                                                                         openingSeason: menu.opened),
                              !Task.isCancelled else { return }
                        loadedSeasons = (menu, choices)
                    }
                }
            }
            if playoffs {
                if let loadedPlayoffs, loadedPlayoffs.request == playoffRequest {
                    playoffTable(playoffSeason.map { loadedPlayoffs.record.duringSeason($0) } ?? loadedPlayoffs.record)
                } else {
                    ProgressView("Loading playoff statistics…")
                }
            } else if let loaded, loaded.0 == request {
                table(loaded.1, playerID: person.id, name: person.name, stat: selection.stat)
            } else {
                ProgressView("Loading game log…")
            }
        }
        .navigationTitle(playoffs ? "Playoff statistics" : person.name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .task(id: identityRequest) {
            guard let identityRequest, loadedIdentity?.request != identityRequest,
                  let person = await LeagueHistoryReader.shared.gameLogPerson(in: game, athlete: identityRequest.athlete),
                  !Task.isCancelled else { return }
            loadedIdentity = (identityRequest, person)
        }
        .task(id: playoffs ? nil : request) {
            guard !playoffs, loaded?.0 != request,
                  let contents = await LeagueHistoryReader.shared.games(for: shown, in: game),
                  !Task.isCancelled else { return }
            loaded = (request, contents)
        }
        .task(id: playoffs ? playoffRequest : nil) {
            guard playoffs, loadedPlayoffs?.request != playoffRequest,
                  let record = await LeagueHistoryReader.shared.playerPlayoffs(in: game, player: person.id),
                  !Task.isCancelled else { return }
            loadedPlayoffs = (playoffRequest, record)
        }
    }

    /// Who the log belongs to: face, name, position and club, and the GM's club's overall for him.
    @ViewBuilder
    private func identity(_ person: BroadcastPerson?) -> some View {
        if let person, let athlete = source.athlete {
            PersonRow(person: person, portrait: 40, file: .athlete(athlete))
                .accessibilityIdentifier("player-game-log-identity")
        } else {
            Text(verbatim: source.person.name).font(.headline)
                .opensPlayerFile(source.athlete.map(PlayerFileTarget.athlete) ?? .player(source.person.id))
        }
    }

    @ViewBuilder
    private func table(_ contents: Contents, playerID: Int, name: String, stat: LeaderStat?) -> some View {
        let columns = contents.columns
        let marked = stat.flatMap(GameLogFigure.init)
        Section {
            if contents.rows.isEmpty {
                Text("No individual games on file.").foregroundStyle(.secondary)
            } else {
                GameLogHeader(columns: columns, marked: marked)
                ForEach(contents.rows) { row in
                    NavigationLink {
                        if let entry = contents.film[row.id], let saved = entry.gameBook {
                            ArchivedBoxDestination(game: game, entry: entry, saved: saved,
                                                   selection: .player(id: playerID, away: row.club == row.away))
                        } else {
                            GameFactsRoom(title: name, when: "\(row.year) · \(Career.weekName(row.week))",
                                          club: game.clubs[row.club].name, result: row.resultLabel(in: game),
                                          facts: row.gameFacts(for: stat))
                        }
                    } label: {
                        GameLogRow(game: game, line: row, columns: columns, marked: marked)
                    }
                    .listRowInsets(GameLogLayout.insets)
                    .accessibilityIdentifier("player-game-log-entry-\(row.id)")
                }
                GameLogTotals(count: contents.rows.count, figures: contents.totals, columns: columns, marked: marked)
            }
        } header: {
            Text(contents.heading)
        } footer: {
            if !contents.rows.isEmpty, let coverage = contents.coverage { Text(coverage) }
        }
    }

    @ViewBuilder
    private func playoffTable(_ record: PlayerPlayoffRecord) -> some View {
        let position = record.games.first?.player.position ?? source.athlete?.position
        let columns = GameLogFigure.columns(for: position, games: [])
        Section {
            if record.games.isEmpty {
                Text("No playoff games on file.").foregroundStyle(.secondary)
            } else {
                GameLogHeader(columns: columns)
                ForEach(record.games) { row in
                    let role = row.player.position ?? position
                    NavigationLink {
                        GameFactsRoom(title: source.person.name, when: "\(row.year) · \(Career.weekName(row.week))",
                                      club: game.clubs[row.club].name, result: row.result(in: game),
                                      facts: [("Game", row.player.line.headline(at: role))]
                                        + row.player.line.supportingFacts(at: role).map { ("", $0) })
                    } label: {
                        GameLogRow(game: game, playoff: row, columns: columns)
                    }
                    .listRowInsets(GameLogLayout.insets)
                    .accessibilityIdentifier("player-playoff-game-\(row.id)")
                }
                GameLogTotals(count: record.games.count, figures: record.total.gameLogFigures, columns: columns)
            }
        } header: {
            Text(verbatim: record.appearanceCount)
        } footer: {
            if let coverage = record.coverage { Text(coverage) }
        }
    }
}

/// One game from a log that has no saved box score: the result and what was filed for the player.
private struct GameFactsRoom: View {
    let title, when, club, result: String
    let facts: [(label: String, value: String)]

    var body: some View {
        List {
            Section {
                Text(verbatim: club)
                Text(verbatim: result)
            } header: { Text(verbatim: when) }
            Section {
                ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                    if fact.label.isEmpty {
                        Text(verbatim: fact.value)
                    } else {
                        LabeledContent(fact.label, value: fact.value)
                    }
                }
            }
        }
        .navigationTitle(title).playerFiles().navigationBarTitleDisplayMode(.inline)
    }
}

/// A player's playoff games, as the Playoffs side of his game log.
struct PlayerPlayoffsRoom: View {
    let game: Career
    let athlete: Athlete

    var body: some View {
        PlayerGameLogRoom(game: game, source: .athlete(athlete, season: game.year), playoffs: true)
    }
}

private extension LeagueHistoryReader {
    func gameLogPerson(in game: Career, athlete: Athlete) -> BroadcastPerson? {
        guard !Task.isCancelled else { return nil }
        let club = game.currentPersonnel(for: athlete.id)?.club
        let affiliation = club.flatMap { game.clubs.indices.contains($0) ? game.clubs[$0].name : nil } ?? "Free agent"
        let range = game.userClub.map { game.marketLine(for: athlete, observer: $0).range }
        return BroadcastPerson(id: athlete.id, career: game.id, name: athlete.name, position: athlete.position.rawValue,
                               affiliation: affiliation, away: false, range: range, line: "")
    }

    /// The seasons the picker offers: every season the player has a line for, newest first.
    func gameLogYears(in game: Career, player: Int, openingSeason: Int) -> [Int]? {
        guard !Task.isCancelled else { return nil }
        var years = Set(game.priorSeasons(player).map(\.year))
        years.insert(openingSeason)
        if game.statistics[player] != nil { years.insert(game.year) }
        return Task.isCancelled ? nil : years.sorted(by: >)
    }

    func playerPlayoffs(in game: Career, player: Int) -> PlayerPlayoffRecord? {
        try? game.playoffRecord(for: player, season: nil, checkingCancellation: Task.checkCancellation)
    }
}
