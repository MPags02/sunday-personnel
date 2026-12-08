import SwiftUI

struct BoxScoreSelection {
    enum Report: String, CaseIterable {
        case team = "Team", players = "Players", charting = "Charting"
    }

    var away: Bool
    var report = Report.team
    var position: Position?

    init(game: GameRecord, career: Career) { away = career.userClub != game.homeID }
}

struct BoxScoreRoom: View {
    let game: GameRecord
    let career: Career
    @State private var selection: BoxScoreSelection

    init(game: GameRecord, career: Career) {
        self.game = game
        self.career = career
        _selection = State(initialValue: BoxScoreSelection(game: game, career: career))
    }

    var body: some View {
        List {
            ScoringSummaryLink(career: career, game: game)
            BoxScoreRows(game: game, career: career, selection: $selection)
        }
        .navigationTitle("Box score").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The rows of a box score, for use in a list. The caller keeps the selection while other rows are on screen.
struct BoxScoreRows: View {
    private struct PlayerRequest: Equatable {
        let careerID: UUID
        let year, week, club: Int
        let game: GameRecord
    }

    let game: GameRecord
    let career: Career
    @Binding var selection: BoxScoreSelection
    @State private var loadedPlayers: (request: PlayerRequest, rows: [BoxScorePlayerRow])?
    private var away: Bool { selection.away }
    private var position: Position? { selection.position }

    var body: some View {
        let club = away ? game.awayID : game.homeID
        Section(game.periodLabel) {
            Picker("Club", selection: $selection.away) {
                Text(career.clubs[game.awayID].name).tag(true)
                Text(career.clubs[game.homeID].name).tag(false)
            }
            .onChange(of: selection.away) { _, _ in selection.position = nil }
        }
        Section {
            Picker("Box score", selection: $selection.report) {
                ForEach(BoxScoreSelection.Report.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)

            if selection.report == .players {
                playerRows(club: club)
            } else {
                teamRows(club: club)
            }
        }
    }

    private func teamRows(club: Int) -> some View {
        let totals: [BoxStat] = [.points, .passing, .rushing, .firstDowns, .sacks, .turnovers, .penalties]
        let stats = selection.report == .team ? totals : BoxStat.allCases.filter { !totals.contains($0) }
        return ForEach(stats, id: \.self) { stat in
            let result = statResult(stat, for: club)
            if (stat != .passesDefended || game.chartsPassBreakups == true)
                && (![BoxStat.onside, .progressions].contains(stat) || !result.plays.isEmpty) {
                NavigationLink {
                    BoxStatFilmRoom(career: career, club: club, stat: stat, plays: result.plays)
                } label: {
                    LabeledContent(stat.title, value: String(result.total))
                }
                .accessibilityIdentifier("box-stat-\(stat.rawValue)")
                .disabled(result.plays.isEmpty)
            }
        }
    }

    private func statResult(_ stat: BoxStat, for club: Int) -> (total: Int, plays: [PlayEvent]) {
        var total = 0
        var plays: [PlayEvent] = []
        for play in game.events {
            guard let value = stat.contribution(play, for: club) else { continue }
            total += value
            plays.append(play)
        }
        return (total, plays)
    }

    @ViewBuilder
    private func playerRows(club: Int) -> some View {
        let request = PlayerRequest(careerID: career.id, year: career.year, week: career.week, club: club, game: game)
        // During a live game the record grows with every snap. The rows on screen stay while the next read
        // runs, so the list no longer blinks to a spinner on each play (#502).
        let shown = loadedPlayers.flatMap { $0.request.careerID == request.careerID && $0.request.club == club ? $0 : nil }
        if let shown {
            let rows = shown.rows
            let positions = Set(rows.compactMap(\.position))
            Picker("Position", selection: $selection.position) {
                Text("All positions").tag(Optional<Position>.none)
                ForEach(Position.allCases.filter { positions.contains($0) }) {
                    Text($0.rawValue).tag(Optional($0))
                }
            }.accessibilityIdentifier("game-position-filter")
            .task(id: request) {
                guard shown.request != request,
                      let rows = await BoxScorePlayerReader.shared.rows(in: career, game: game, club: club),
                      !Task.isCancelled else { return }
                loadedPlayers = (request, rows)
            }
            ForEach(rows.filter { position == nil || $0.position == position }) { row in
                NavigationLink {
                    GameRoom(game: game, career: career, playerID: row.id)
                } label: {
                    GameLineLabel(career: career.id, id: row.id, team: career.clubs[club].name, away: away,
                                  name: row.name, position: row.position, summary: row.summary, file: .player(row.id))
                }.accessibilityIdentifier("box-player-\(row.id)")
            }
        } else {
            ProgressView("Loading players…")
                .task(id: request) {
                    guard let rows = await BoxScorePlayerReader.shared.rows(in: career, game: game, club: club),
                          !Task.isCancelled else { return }
                    loadedPlayers = (request, rows)
                }
        }
    }
}

private struct BoxScorePlayerRow: Identifiable {
    let id: Int
    let position: Position?
    let name, summary: String
    let dropbacks: Int
}

private actor BoxScorePlayerReader {
    static let shared = BoxScorePlayerReader()

    func rows(in career: Career, game: GameRecord, club: Int) -> [BoxScorePlayerRow]? {
        guard !Task.isCancelled else { return nil }
        let participants = game.participants(for: club)
        guard !participants.isEmpty else { return [] }
        let people = career.currentPersonnel()
        var passers: [BoxScorePlayerRow] = [], others: [BoxScorePlayerRow] = []
        for id in participants {
            guard !Task.isCancelled else { return nil }
            guard let line = game.players[id] else { continue }
            let person = people[id]?.player
            let last = person == nil ? career.priorSeasons(id).last : nil
            let position = person?.position ?? last?.position
            let row = BoxScorePlayerRow(id: id, position: position,
                                        name: person?.name ?? last?.name ?? "Player \(id)",
                                        summary: line.headline(at: position), dropbacks: line.attempts + line.sacksTaken)
            if row.position == .qb && row.dropbacks > 0 { passers.append(row) }
            else { others.append(row) }
        }
        return passers.sorted { $0.dropbacks == $1.dropbacks ? $0.id < $1.id : $0.dropbacks > $1.dropbacks } + others
    }
}

private struct BoxStatFilmRow: Identifiable {
    let play: PlayEvent
    let club: String
    let film: PlayFilm
    var id: Int { play.id }
}

private actor BoxStatFilmReader {
    static let shared = BoxStatFilmReader()

    func rows(in career: Career, plays: [PlayEvent], stat: BoxStat) -> [BoxStatFilmRow]? {
        guard !Task.isCancelled else { return nil }
        let name = career.filmNameLookup()
        var rows: [BoxStatFilmRow] = []
        rows.reserveCapacity(plays.count)
        for play in plays {
            guard !Task.isCancelled else { return nil }
            let club = career.clubs[play.filmClubID].name
            let film = play.film(name: name, focus: stat, clubName: { career.clubs[$0].name })
            rows.append(BoxStatFilmRow(play: play, club: club, film: film))
        }
        return rows
    }
}

private struct BoxStatFilmRoom: View {
    private struct Request: Equatable {
        let career: UUID
        let year, week, club: Int
        let stat: BoxStat
        let plays: [PlayEvent]
    }

    let career: Career
    let club: Int
    let stat: BoxStat
    let plays: [PlayEvent]
    @State private var loaded: (request: Request, rows: [BoxStatFilmRow])?

    var body: some View {
        let request = Request(career: career.id, year: career.year, week: career.week,
                              club: club, stat: stat, plays: plays)
        List {
            Section {
                if let loaded, loaded.request == request {
                    ForEach(loaded.rows) { row in
                        FilmRow(play: row.play, club: row.club, film: row.film)
                    }
                } else {
                    ProgressView("Loading plays…")
                }
            } header: {
                Text(stat.title).font(.title2.bold()).foregroundStyle(.primary)
                    .textCase(nil).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .navigationTitle(career.clubs[club].name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .task(id: request) {
            guard loaded?.request != request,
                  let rows = await BoxStatFilmReader.shared.rows(in: career, plays: plays, stat: stat),
                  !Task.isCancelled else { return }
            loaded = (request, rows)
        }
    }
}

struct GameLineLabel: View {
    let career: UUID
    let id: Int
    let team: String
    let away: Bool
    let name: String
    let position: Position?
    let summary: String
    /// Whose file the name opens, where the row around it opens something else (#500).
    var file: PlayerFileTarget? = nil

    var body: some View {
        HStack {
            PlayerPortraitView(portrait: PlayerPortrait(career: career, player: id, affiliation: team, away: away))
                .frame(width: 32, height: 36)
            VStack(alignment: .leading) {
                Text([position?.rawValue, name].compactMap { $0 }.joined(separator: " · ")).font(.headline)
                    .opensPlayerFile(file)
                Text(summary).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct FilmRow: View {
    let play: PlayEvent
    let club: String
    let film: PlayFilm
    @State private var expanded = false

    var body: some View {
        if film.chart.isEmpty { summary }
        else {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(film.chart) { fact in factRow(fact) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
            } label: { summary }
            .accessibilityIdentifier("snap-\(play.id)")
            .accessibilityHint("Show or hide the snap chart")
        }
    }

    private enum Outcome: String, CaseIterable {
        case touchdown = "Touchdown"
        case sack = "Sack"
        case turnover = "Turnover"

        func matches(_ play: PlayEvent) -> Bool {
            switch self {
            case .touchdown: play.points >= 6
            case .sack: play.kind == .sack
            case .turnover: play.turnoverLostBy != nil || play.contactFumble?.lost == true
            }
        }

        var tint: Color {
            switch self {
            case .touchdown: Color(uiColor: .systemGreen)
            case .sack: Color(uiColor: .systemOrange)
            case .turnover: Color(uiColor: .systemRed)
            }
        }
    }

    private var summary: some View {
        let outcomes = Outcome.allCases.filter { $0.matches(play) }
        // The film headline already names sacks and touchdowns, so announce those once.
        let result = outcomes.contains(.turnover) ? "Turnover. \(film.result)" : film.result
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(play.filmClock) · \(club)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            if play.showsOffensiveDown || !outcomes.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) { badges(outcomes) }.fixedSize()
                    VStack(alignment: .leading, spacing: 4) { badges(outcomes) }
                }
            }
            Text(film.result).font(.headline).foregroundStyle(.primary)
            ForEach(film.credits) { fact in factRow(fact) }
        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 2).accessibilityElement(children: .combine)
            .accessibilityLabel(Text(verbatim: (["\(play.filmSituation), \(club)", result] + film.credits.map(\.line)).joined(separator: ", ")))
    }

    @ViewBuilder
    private func badges(_ outcomes: [Outcome]) -> some View {
        if play.showsOffensiveDown { badge(play.downAndSpot, tint: .secondary) }
        ForEach(outcomes, id: \.self) { outcome in
            badge(outcome.rawValue, tint: outcome.tint)
        }
    }

    private func badge(_ title: String, tint: Color) -> some View {
        Text(verbatim: title)
            .font(.caption.weight(.semibold)).monospacedDigit()
            .foregroundStyle(.primary)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(tint.opacity(0.18), in: Capsule())
    }

    private func factRow(_ fact: FilmFact) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: fact.label + ":").foregroundStyle(.secondary)
            Text(verbatim: fact.value).foregroundStyle(.primary)
        }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: fact.line))
    }
}
