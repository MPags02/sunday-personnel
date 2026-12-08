import SwiftUI

private struct FilmArchiveRead: Equatable {
    let career: UUID
    let year, week, films: Int
    let club: Int?

    init(_ game: Career) {
        career = game.id
        year = game.year
        week = game.week
        films = game.filmArchive?.count ?? 0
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
    /// The GM's club when only its games are listed.
    let club: Int?
    let words: [String]

    var isUnfiltered: Bool { season == nil && club == nil && words.isEmpty }

    func includes(_ row: FilmArchiveRow) -> Bool {
        let entry = row.entry
        guard season == nil || season == entry.year else { return false }
        guard club == nil || club == entry.home || club == entry.away else { return false }
        return words.allSatisfy { word in
            if let number = Int(word) { return number == entry.year || (entry.week <= 18 && number == entry.week) }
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
            let label = "\(entry.year) \(Career.weekName(entry.week)) \(game.clubs[entry.away].name) \(game.clubs[entry.home].name)"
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
    @State private var ownOnly = true
    @State private var query = ""
    @State private var loaded: (request: FilmArchiveRead, directory: FilmArchiveDirectory)?
    @State private var filtered: (request: FilmArchiveFilter, rows: [FilmArchiveRow])?

    var body: some View {
        let request = FilmArchiveRead(game)
        let directory = loaded.flatMap { $0.request == request ? $0.directory : nil }
        let filter = FilmArchiveFilter(archive: request, season: season, club: ownOnly ? game.userClub : nil,
                                       words: query.split(whereSeparator: \.isWhitespace).map(String.init))
        let filterRequest = directory != nil && !filter.isUnfiltered ? filter : nil
        let rows = filter.isUnfiltered ? directory?.rows : filtered.flatMap { $0.request == filter ? $0.rows : nil }
        List {
            Section {
                if game.userClub != nil {
                    Picker("Games", selection: $ownOnly) {
                        Text("My club").tag(true)
                        Text("All games").tag(false)
                    }
                    .pickerStyle(.segmented).accessibilityIdentifier("film-archive-scope")
                }
                Picker("Season", selection: $season) {
                    Text("All seasons").tag(Optional<Int>.none)
                    ForEach(directory?.seasons ?? [], id: \.self) { year in
                        Text(String(year)).tag(Optional(year))
                    }
                }
                .accessibilityIdentifier("film-archive-season")
            }
            if let rows, rows.isEmpty {
                Group {
                    if query.isEmpty {
                        ContentUnavailableView("No games on file", systemImage: "film")
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
                .accessibilityIdentifier("film-archive-empty")
            }
            ForEach(rows ?? []) { row in
                let entry = row.entry
                Section {
                    NavigationLink {
                        ArchivedGameRoom(game: game, entry: entry)
                    } label: {
                        FilmArchiveCard(game: game, entry: entry)
                    }
                    .accessibilityIdentifier("film-archive-game-\(entry.id)")
                }
                .listSectionSpacing(8)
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
        .navigationTitle("Film archive").playerFiles().navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Club, week or playoff round")
    }
}

/// One archived game as a small scoreboard: both clubs, the score, and the GM's result when his club played.
private struct FilmArchiveCard: View {
    let game: Career
    let entry: FilmEntry

    var body: some View {
        let own = game.userClub.flatMap { club -> (Int, Int)? in
            if club == entry.home { return (entry.homePoints, entry.awayPoints) }
            if club == entry.away { return (entry.awayPoints, entry.homePoints) }
            return nil
        }
        let when = "\(entry.year) · \(Career.weekName(entry.week))"
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: when).font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                Spacer()
                if let own {
                    Text(verbatim: own.0 > own.1 ? "W" : (own.0 < own.1 ? "L" : "T")).font(.caption.weight(.bold))
                        .foregroundStyle(own.0 > own.1 ? Palette.gain : (own.0 < own.1 ? Palette.alert : Color.secondary))
                }
            }
            line(club: entry.away, points: entry.awayPoints, won: entry.awayPoints > entry.homePoints)
            line(club: entry.home, points: entry.homePoints, won: entry.homePoints > entry.awayPoints)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(when), \(game.clubs[entry.away].name) \(entry.awayPoints) at \(game.clubs[entry.home].name) \(entry.homePoints)"))
    }

    private func line(club: Int, points: Int, won: Bool) -> some View {
        HStack(spacing: 8) {
            ClubCrest(club: club).frame(width: 24, height: 24)
            Text(verbatim: game.clubs[club].name).font(.subheadline.weight(won ? .bold : .regular))
                .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Text(verbatim: String(points)).font(.system(.headline, design: .serif).weight(won ? .bold : .regular))
                .monospacedDigit().foregroundStyle(Color.primary)
        }
    }
}

/// An archived game, in the same layout as the Game day tab.
struct ArchivedGameRoom: View {
    let game: Career
    let entry: FilmEntry

    var body: some View {
        GameDayRoom(source: .film(entry), career: game)
    }
}

/// A saved box score, or one player's game in it, opened from a game log or a schedule.
struct ArchivedBoxDestination: View {
    enum Selection {
        case teams
        case player(id: Int, away: Bool)
    }

    let game: Career
    let entry: any GameBookFixture
    let saved: ArchivedGameBook
    private let selection: Selection

    init(game: Career, entry: any GameBookFixture, saved: ArchivedGameBook, selection: Selection = .teams) {
        self.game = game
        self.entry = entry
        self.saved = saved
        self.selection = selection
    }

    private var source: GameSource {
        if let film = entry as? FilmEntry { return .film(film) }
        return .book(entry, saved)
    }

    var body: some View {
        switch selection {
        case .teams:
            GameDayRoom(source: source, career: game)
        case .player(let id, _):
            GameSheetLoader(source: source, career: game) { sheet in
                if sheet.people[id] != nil {
                    PlayerGameRoom(sheet: sheet, career: game, playerID: id, showsResult: true)
                } else {
                    ContentUnavailableView("Box score unavailable", systemImage: "list.bullet")
                }
            }
        }
    }
}

/// The box score of a regular-season game the GM's club did not play, rebuilt from the league's filed figures (#504).
struct LeagueBoxDestination: View {
    let game: Career
    let fixture: Fixture

    var body: some View {
        if let saved = game.leagueBoxScore(year: game.year, fixture: fixture.id) {
            ArchivedBoxDestination(game: game, entry: saved.result, saved: saved.book)
        } else {
            ContentUnavailableView("Box score unavailable", systemImage: "list.bullet",
                                   description: Text("The league kept no player figures for this game."))
        }
    }
}
