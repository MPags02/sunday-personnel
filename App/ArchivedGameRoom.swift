import SwiftUI

private struct FilmArchiveRead: Equatable {
    let career: UUID
    let year, week, films, regularSeasonWeeks: Int
    let club: Int?

    init(_ game: Career) {
        career = game.id
        year = game.year
        week = game.week
        films = game.filmArchive?.count ?? 0
        regularSeasonWeeks = game.regularSeasonWeeks
        club = game.userClub
    }
}

private struct FilmArchiveRow: Identifiable {
    let entry: FilmEntry
    let searchLabel: String

    var id: Int { entry.id }
}

private struct FilmArchiveDirectory {
    let rows: [FilmArchiveRow]
    let seasons: [Int]
}

private struct FilmArchiveFilter: Equatable {
    let archive: FilmArchiveRead
    let season: Int?
    let words: [String]

    var isUnfiltered: Bool { season == nil && words.isEmpty }

    func includes(_ row: FilmArchiveRow) -> Bool {
        let entry = row.entry
        guard season == nil || season == entry.year else { return false }
        return words.allSatisfy { word in
            if let number = Int(word) { return number == entry.year || (entry.week <= archive.regularSeasonWeeks && number == entry.week) }
            return row.searchLabel.localizedCaseInsensitiveContains(word)
        }
    }
}

extension LeagueHistoryReader {
    fileprivate func filmDirectory(in game: Career) -> FilmArchiveDirectory? {
        guard !Task.isCancelled else { return nil }
        var rows: [FilmArchiveRow] = []
        var seasons: Set<Int> = []
        for entry in game.clubFilmArchive.reversed() {
            guard !Task.isCancelled else { return nil }
            let label = "\(entry.year) \(game.weekName(for: entry.week)) \(game.clubs[entry.away].name) \(game.clubs[entry.home].name)"
            rows.append(FilmArchiveRow(entry: entry, searchLabel: label))
            seasons.insert(entry.year)
        }
        return FilmArchiveDirectory(rows: rows, seasons: seasons.sorted(by: >))
    }

    fileprivate func filmRows(in directory: FilmArchiveDirectory, matching filter: FilmArchiveFilter) -> [FilmArchiveRow]? {
        var matches: [FilmArchiveRow] = []
        for row in directory.rows {
            guard !Task.isCancelled else { return nil }
            if filter.includes(row) { matches.append(row) }
        }
        return matches
    }
}

struct FilmIndex: View {
    let game: Career
    @State private var season: Int?
    @State private var query = ""
    @State private var loaded: (request: FilmArchiveRead, directory: FilmArchiveDirectory)?
    @State private var filtered: (request: FilmArchiveFilter, rows: [FilmArchiveRow])?

    var body: some View {
        let request = FilmArchiveRead(game)
        let directory = loaded.flatMap { $0.request == request ? $0.directory : nil }
        let filter = FilmArchiveFilter(archive: request, season: season,
                                       words: query.split(whereSeparator: \.isWhitespace).map(String.init))
        let filterRequest = directory != nil && !filter.isUnfiltered ? filter : nil
        let rows = filter.isUnfiltered ? directory?.rows : filtered.flatMap { $0.request == filter ? $0.rows : nil }
        List {
            Picker("Season", selection: $season) {
                Text("All seasons").tag(Optional<Int>.none)
                ForEach(directory?.seasons ?? [], id: \.self) { year in
                    Text(String(year)).tag(Optional(year))
                }
            }
            .accessibilityIdentifier("film-archive-season")
            if let rows, rows.isEmpty {
                ContentUnavailableView.search(text: query).accessibilityIdentifier("film-archive-empty")
            }
            ForEach(rows ?? []) { row in
                let entry = row.entry
                NavigationLink {
                    ArchivedGameRoom(game: game, entry: entry)
                } label: {
                    VStack(alignment: .leading) {
                        Text("\(String(entry.year)) · \(game.weekName(for: entry.week))").font(.caption)
                        Text("\(game.clubs[entry.away].name) \(entry.awayPoints) at \(game.clubs[entry.home].name) \(entry.homePoints)")
                    }
                }
                .accessibilityIdentifier("film-archive-game-\(entry.id)")
            }
        }
        .overlay {
            if rows == nil { ProgressView(directory == nil ? "Loading film archive…" : "Finding games…") }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let directory = await LeagueHistoryReader.shared.filmDirectory(in: game),
                  !Task.isCancelled else { return }
            loaded = (request, directory)
        }
        .task(id: filterRequest) {
            guard let filterRequest, let directory, filtered?.request != filterRequest,
                  let matches = await LeagueHistoryReader.shared.filmRows(in: directory, matching: filterRequest),
                  !Task.isCancelled else { return }
            filtered = (filterRequest, matches)
        }
        .navigationTitle("Film archive").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Club, week or playoff round")
    }
}

private struct ArchivedGameRead: Equatable {
    let career: UUID
    let currentYear, week, season, fixture: Int

    init(_ game: Career, entry: any GameBookFixture) {
        career = game.id
        currentYear = game.year
        week = game.week
        season = entry.year
        fixture = entry.fixture
    }
}

private struct ArchivedGameFilm {
    struct Row: Identifiable {
        let play: PlayEvent
        let film: PlayFilm
        var id: Int { play.id }
    }

    let playback: ArchivedFilmPlayback
    let rows: [Row]
}

private enum ArchivedBoxRead {
    case unavailable
    case loaded(GameBook, ArchivedFilmPlayback?)
}

extension LeagueHistoryReader {
    fileprivate func archivedFilm(in game: Career, entry: FilmEntry) -> ArchivedGameFilm? {
        guard !Task.isCancelled else { return nil }
        let playback = entry.loadPlayback()
        let name = game.filmNameLookup()
        let rows = playback.keyPlays.map { play in
            let note = entry.reviewPlayID == play.id ? entry.reviewNote : nil
            let film = play.film(name: name, staffReview: note, clubName: { game.clubs[$0].name },
                                 finalChance: entry.finalChancePlayID == play.id)
            return ArchivedGameFilm.Row(play: play, film: film)
        }
        return ArchivedGameFilm(playback: playback, rows: rows)
    }

    fileprivate func archivedBox(_ saved: ArchivedGameBook, film: FilmEntry?,
                                  playback: ArchivedFilmPlayback?) -> ArchivedBoxRead? {
        guard !Task.isCancelled else { return nil }
        guard let book = saved.read() else { return .unavailable }
        return .loaded(book, playback ?? film?.loadPlayback())
    }
}

struct ArchivedGameRoom: View {
    let game: Career
    let entry: FilmEntry
    @State private var loaded: (request: ArchivedGameRead, content: ArchivedGameFilm)?

    var body: some View {
        let request = ArchivedGameRead(game, entry: entry)
        let content = loaded.flatMap { $0.request == request ? $0.content : nil }
        List {
            Section {
                ClubScoreLine(club: game.clubs[entry.away], points: entry.awayPoints, away: true)
                ClubScoreLine(club: game.clubs[entry.home], points: entry.homePoints, away: false)
            } header: { Text("\(String(entry.year)) · \(game.weekName(for: entry.week))") }
            if let content {
                ScoringSummaryLink(career: game, archive: entry, playback: content.playback)
            }
            if let saved = entry.gameBook {
                NavigationLink("Box score") {
                    ArchivedBoxDestination(game: game, entry: entry, saved: saved, playback: content?.playback)
                }
            }
            Section("Key plays") {
                if let content {
                    ForEach(content.rows) { row in
                        FilmRow(play: row.play, club: game.clubs[row.play.filmClubID].name, film: row.film)
                    }
                } else {
                    ProgressView("Loading key plays…")
                }
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let content = await LeagueHistoryReader.shared.archivedFilm(in: game, entry: entry),
                  !Task.isCancelled else { return }
            loaded = (request, content)
        }
        .navigationTitle("Key plays")
    }
}

struct ArchivedBoxDestination: View {
    enum Selection {
        case teams
        case player(id: Int, away: Bool)
    }

    let game: Career
    let entry: any GameBookFixture
    let saved: ArchivedGameBook
    let playback: ArchivedFilmPlayback?
    private let selection: Selection
    @State private var loaded: (request: ArchivedGameRead, content: ArchivedBoxRead)?

    init(game: Career, entry: any GameBookFixture, saved: ArchivedGameBook,
         playback: ArchivedFilmPlayback? = nil, selection: Selection = .teams) {
        self.game = game
        self.entry = entry
        self.saved = saved
        self.playback = playback
        self.selection = selection
    }

    var body: some View {
        let request = ArchivedGameRead(game, entry: entry)
        let content = loaded.flatMap { $0.request == request ? $0.content : nil }
        Group {
            switch content {
            case .loaded(let book, let film):
                destination(book, playback: film)
            case .unavailable:
                ContentUnavailableView("Box score unavailable", systemImage: "list.bullet")
            case nil:
                ProgressView("Loading box score…")
            }
        }
        .task(id: request) {
            let film: FilmEntry?
            switch selection {
            case .teams: film = entry as? FilmEntry
            case .player: film = nil
            }
            guard loaded?.request != request,
                  let content = await LeagueHistoryReader.shared.archivedBox(saved, film: film, playback: playback),
                  !Task.isCancelled else { return }
            loaded = (request, content)
        }
    }

    @ViewBuilder
    private func destination(_ book: GameBook, playback: ArchivedFilmPlayback?) -> some View {
        switch selection {
        case .teams:
            ArchivedBoxRoom(game: game, entry: entry, book: book, playback: playback)
        case .player(let id, let away):
            if let player = (away ? book.away : book.home).first(where: { $0.id == id }) {
                ArchivedPlayerGameRoom(game: game, entry: entry, book: book, player: player, away: away)
            } else {
                ContentUnavailableView("Box score unavailable", systemImage: "list.bullet")
            }
        }
    }
}

struct ArchivedBoxRoom: View {
    let game: Career
    let entry: any GameBookFixture
    let book: GameBook
    let playback: ArchivedFilmPlayback?
    @State private var away: Bool
    @State private var showPlayers = false
    @State private var position: Position?

    init(game: Career, entry: any GameBookFixture, book: GameBook, playback: ArchivedFilmPlayback?) {
        self.game = game
        self.entry = entry
        self.book = book
        self.playback = playback
        _away = State(initialValue: game.userClub != entry.home)
    }

    var body: some View {
        let team = game.clubs[away ? entry.away : entry.home].name
        let players = away ? book.away : book.home
        List {
            if let film = entry as? FilmEntry, let playback {
                ScoringSummaryLink(career: game, archive: film, playback: playback)
            }
            Picker("Club", selection: $away) {
                Text(game.clubs[entry.away].name).tag(true)
                Text(game.clubs[entry.home].name).tag(false)
            }
            Picker("Box score", selection: $showPlayers) {
                Text("Team").tag(false)
                Text("Players").tag(true)
            }.pickerStyle(.segmented)
            if showPlayers {
                Picker("Position", selection: $position) {
                    Text("All positions").tag(Optional<Position>.none)
                    ForEach(Position.allCases.filter { pos in players.contains { $0.position == pos } }) {
                        Text($0.rawValue).tag(Optional($0))
                    }
                }
                ForEach(players.filter { position == nil || $0.position == position }) { player in
                    NavigationLink {
                        ArchivedPlayerGameRoom(game: game, entry: entry, book: book, player: player, away: away)
                    } label: {
                        GameLineLabel(career: game.id, id: player.id, team: team, away: away, name: player.name,
                                      position: player.position, summary: player.line.headline(at: player.position))
                    }.accessibilityIdentifier("saved-game-player-\(player.id)")
                }
            } else {
                ForEach(book.totals) { total in
                    LabeledContent(total.label, value: String(away ? total.away : total.home))
                }
            }
        }
        .navigationTitle("\(String(entry.year)) · \(game.weekName(for: entry.week))")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: away) { _, _ in position = nil }
    }
}

struct ArchivedPlayerGameRoom: View {
    let game: Career
    let entry: any GameBookFixture
    let book: GameBook
    let player: GameBook.Player
    let away: Bool

    var body: some View {
        let team = game.clubs[away ? entry.away : entry.home].name
        List {
            if let face = PlayerCardFace(archived: player, career: game.id, club: team, entry: entry, away: away,
                                         regularSeasonWeeks: game.regularSeasonWeeks) {
                FootballPlayerCard(face: face).accessibilityIdentifier("saved-game-player-card")
            }
            let headline = player.line.headline(at: player.position)
            Text(headline).font(.headline)
            StatLineTables(line: player.line, position: player.position, rowName: "Game")
            if let recorded = book.sackPlays {
                let allowed = recorded.filter { $0.sackAllowedBy == player.id }
                if !allowed.isEmpty {
                    NavigationLink("Watch sacks allowed · \(allowed.count)") {
                        let name = game.filmNameLookup()
                        List(allowed) { play in
                            FilmRow(play: play, club: game.clubs[play.offenseID].name, film: play.film(name: name, focus: .sacks))
                        }.navigationTitle("Sacks allowed")
                    }
                }
            }
            let facts = player.line.supportingFacts(at: player.position)
            if !facts.isEmpty {
                DisclosureGroup("Full box score") {
                    ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in Text(fact) }
                }
            }
        }.navigationTitle(player.name).navigationBarTitleDisplayMode(.inline)
    }
}
