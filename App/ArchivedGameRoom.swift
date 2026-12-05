import SwiftUI

struct FilmIndex: View {
    let game: Career
    @State private var season: Int?
    @State private var query = ""

    var body: some View {
        let archive = game.clubFilmArchive
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let matches = archive.reversed().filter { entry in
            guard season == nil || season == entry.year else { return false }
            let label = "\(entry.year) \(game.weekName(for: entry.week)) \(game.clubs[entry.away].name) \(game.clubs[entry.home].name)"
            return words.allSatisfy { word in
                if let number = Int(word) { return number == entry.year || (entry.week <= game.regularSeasonWeeks && number == entry.week) }
                return label.localizedCaseInsensitiveContains(word)
            }
        }
        List {
            Picker("Season", selection: $season) {
                Text("All seasons").tag(Optional<Int>.none)
                ForEach(Set(archive.map(\.year)).sorted(by: >), id: \.self) { year in
                    Text(String(year)).tag(Optional(year))
                }
            }
            if matches.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(matches) { entry in
                NavigationLink {
                    ArchivedGameRoom(game: game, entry: entry)
                } label: {
                    VStack(alignment: .leading) {
                        Text("\(String(entry.year)) · \(game.weekName(for: entry.week))").font(.caption)
                        Text("\(game.clubs[entry.away].name) \(entry.awayPoints) at \(game.clubs[entry.home].name) \(entry.homePoints)")
                    }
                }
            }
        }
        .navigationTitle("Film archive").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Club, week or playoff round")
    }
}

struct ArchivedGameRoom: View {
    let game: Career
    let entry: FilmEntry
    var body: some View {
        let name = game.filmNameLookup()
        List {
            Section {
                ClubScoreLine(club: game.clubs[entry.away], points: entry.awayPoints, away: true)
                ClubScoreLine(club: game.clubs[entry.home], points: entry.homePoints, away: false)
            } header: { Text("\(String(entry.year)) · \(game.weekName(for: entry.week))") }
            ScoringSummaryLink(career: game, archive: entry)
            if let saved = entry.gameBook {
                NavigationLink("Box score") {
                    if let book = saved.read() {
                        ArchivedBoxRoom(game: game, entry: entry, book: book)
                    } else {
                        ContentUnavailableView("Box score unavailable", systemImage: "list.bullet")
                    }
                }
            }
            Section("Key plays") {
                ForEach(entry.keyPlays) { play in
                    let note = entry.reviewPlayID == play.id ? entry.reviewNote : nil
                    FilmRow(play: play, club: game.clubs[play.filmClubID].name,
                            film: play.film(name: name, staffReview: note, clubName: { game.clubs[$0].name },
                                            finalChance: entry.finalChancePlayID == play.id))
                }
            }
        }.navigationTitle("Key plays").navigationBarTitleDisplayMode(.inline)
    }
}

struct ArchivedBoxRoom: View {
    let game: Career
    let entry: any GameBookFixture
    let book: GameBook
    @State private var away: Bool
    @State private var showPlayers = false
    @State private var position: Position?

    init(game: Career, entry: any GameBookFixture, book: GameBook) {
        self.game = game
        self.entry = entry
        self.book = book
        _away = State(initialValue: game.userClub != entry.home)
    }

    var body: some View {
        let team = game.clubs[away ? entry.away : entry.home].name
        let players = away ? book.away : book.home
        List {
            if let film = entry as? FilmEntry { ScoringSummaryLink(career: game, archive: film) }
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
            if let face = PlayerCardFace(archived: player, career: game.id, club: team, entry: entry, away: away) {
                FootballPlayerCard(face: face)
            }
            let headline = player.line.headline(at: player.position)
            Text(headline).font(.headline)
            if let recorded = book.sackPlays {
                let allowed = recorded.filter { $0.sackAllowedBy == player.id }
                if !allowed.isEmpty {
                    NavigationLink("Watch sacks allowed · \(allowed.count)") {
                        let name = game.filmNameLookup()
                        List(allowed) { play in
                            FilmRow(play: play, club: game.clubs[play.offenseID].name, film: play.film(name: name, focus: .sacks))
                        }.navigationTitle("Sacks allowed").navigationBarTitleDisplayMode(.inline)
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
