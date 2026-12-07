import SwiftUI

struct DraftTradePartnersRoom: View {
    @EnvironmentObject var store: FrontOffice
    let pick: PickRight

    var body: some View {
        List {
            if let game = store.career, let board = game.draft, board.onClock == pick {
                Section("Offering \(game.pickLabel(pick))") {
                    ForEach(board.tradePartners(for: pick.owner, among: game.clubs)) { partner in
                        NavigationLink {
                            TradeDesk(club: pick.owner, partner: partner.id, offering: pick)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(partner.club.name)
                                Text(partner.nextPickLabel).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.accessibilityIdentifier("draft-partner-\(partner.id)")
                    }
                }
            }
        }.navigationTitle("Trade this pick").navigationBarTitleDisplayMode(.inline)
    }
}

struct HistoryHonorsRead: Equatable {
    let career: UUID
    let year, week, seasons, ballots: Int
    let phase: LeaguePhase?
    let season: Int?

    init(_ game: Career, season: Int? = nil) {
        career = game.id
        year = game.year
        week = game.week
        seasons = game.history.count
        ballots = game.honorRolls?.count ?? 0
        phase = game.market?.phase
        self.season = season
    }
}

private struct TransactionHistoryRow: Identifiable {
    let id: Int
    let period: String
    let summary: String
}

extension LeagueHistoryReader {
    fileprivate func transactions(in game: Career, year: Int) -> [TransactionHistoryRow]? {
        guard !Task.isCancelled else { return nil }
        let entries = (game.market?.transactions(in: year) ?? []).reversed()
        guard let summaries = try? game.wireLines(entries, checkingCancellation: { try Task.checkCancellation() }),
              !Task.isCancelled else { return nil }
        return zip(entries, summaries).enumerated().map { offset, pair in
            let (entry, summary) = pair
            let period = entry.phase == .season ? "Week \(entry.week)" : entry.phase.rawValue
            return TransactionHistoryRow(id: offset, period: period, summary: summary)
        }
    }
}

struct TransactionHistoryRoom: View {
    let game: Career
    let year: Int
    @State private var loaded: (year: Int, rows: [TransactionHistoryRow])?

    var body: some View {
        let rows = loaded.flatMap { $0.year == year ? $0.rows : nil }
        List(rows ?? []) { row in
            VStack(alignment: .leading) {
                Text(row.period).font(.caption)
                Text(row.summary)
            }
        }
        .overlay {
            if rows == nil { ProgressView("Loading transactions…") }
        }
        .task(id: year) {
            guard loaded?.year != year,
                  let rows = await LeagueHistoryReader.shared.transactions(in: game, year: year),
                  !Task.isCancelled else { return }
            loaded = (year, rows)
        }
        .navigationTitle("\(String(year)) transactions").navigationBarTitleDisplayMode(.inline)
    }
}

private struct RetirementDirectoryRow: Identifiable {
    let player: RetiredPlayer
    let position, club, year: String

    var id: Int { player.id }

    func matches(_ term: String) -> Bool {
        player.athlete.name.localizedStandardContains(term)
            || position.localizedStandardContains(term)
            || club.localizedStandardContains(term)
            || year.localizedStandardContains(term)
    }
}

private struct RetirementDirectorySearch: Equatable {
    let terms: [String]
    let club: Int?

    var isUnfiltered: Bool { terms.isEmpty && club == nil }
}

extension LeagueHistoryReader {
    fileprivate func retirementRows(in game: Career) -> [RetirementDirectoryRow]? {
        guard !Task.isCancelled else { return nil }
        return game.retirementDirectory.map { player in
            RetirementDirectoryRow(player: player, position: player.athlete.position.rawValue,
                                   club: game.retirementClub(player), year: String(player.year))
        }
    }

    fileprivate func retiredPlayers(matching search: RetirementDirectorySearch,
                                    in directory: [RetirementDirectoryRow]) -> [RetirementDirectoryRow]? {
        var matches: [RetirementDirectoryRow] = []
        for row in directory {
            guard !Task.isCancelled else { return nil }
            if let club = search.club, row.player.clubID != club { continue }
            if search.terms.allSatisfy(row.matches) { matches.append(row) }
        }
        return matches
    }
}

struct RetirementDirectoryRoom: View {
    let game: Career
    @State private var query = ""
    @State private var ownClub = false
    @State private var directory: [RetirementDirectoryRow]?
    @State private var loadedMatches: (search: RetirementDirectorySearch, rows: [RetirementDirectoryRow])?

    var body: some View {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let search = RetirementDirectorySearch(terms: terms, club: ownClub ? game.userClub : nil)
        let request = directory != nil && !search.isUnfiltered ? search : nil
        let rows = search.isUnfiltered ? directory : loadedMatches.flatMap { $0.search == search ? $0.rows : nil }
        List {
            if game.userClub != nil { Toggle("My club only", isOn: $ownClub) }
            if let rows, rows.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(rows ?? []) { row in
                NavigationLink {
                    AthleteCard(athlete: row.player.athlete, line: nil)
                } label: {
                    VStack(alignment: .leading) {
                        Text(row.player.athlete.name).font(.headline)
                        Text("\(row.position) · \(row.club) · \(row.year)").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("retired-player-\(row.id)")
            }
        }
        .overlay {
            if rows == nil {
                ProgressView(directory == nil ? "Loading retired players…" : "Searching retired players…")
            }
        }
        .task {
            guard directory == nil, let rows = await LeagueHistoryReader.shared.retirementRows(in: game),
                  !Task.isCancelled else { return }
            directory = rows
        }
        .task(id: request) {
            guard let request, let directory, loadedMatches?.search != request,
                  let rows = await LeagueHistoryReader.shared.retiredPlayers(matching: request, in: directory),
                  !Task.isCancelled else { return }
            loadedMatches = (request, rows)
        }
        .navigationTitle("Retired players")
        .searchable(text: $query, prompt: "Player, position, last club or year")
    }
}

struct HistoricalPlayoffsRoom: View {
    let game: Career
    let year: Int
    let results: [RecordedPlayoffGame]
    @State private var query = ""

    var body: some View {
        let visible = results.filter { item in
            let match = item.result
            let label = "\(Career.weekName(match.week)) \(game.clubs[match.away].name) \(game.clubs[match.home].name)"
            return query.isEmpty || label.localizedCaseInsensitiveContains(query)
        }
        List {
            if results.count < 13 { Text("\(results.count) of 13 playoff results on file").foregroundStyle(.secondary) }
            if visible.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(visible) { item in
                let result = item.result
                let label = VStack(alignment: .leading) {
                    Text(Career.weekName(result.week)).font(.caption).foregroundStyle(.secondary)
                    Text("\(game.clubs[result.away].name) \(result.awayPoints) at \(game.clubs[result.home].name) \(result.homePoints)")
                }
                switch item {
                case .film(let entry):
                    NavigationLink { ArchivedGameRoom(game: game, entry: entry) } label: { label }
                case .box(let entry):
                    NavigationLink {
                        ArchivedBoxDestination(game: game, entry: entry, saved: entry.book)
                    } label: { label }
                }
            }
        }.navigationTitle("\(String(year)) playoff results")
        .searchable(text: $query, prompt: "Club or playoff round")
    }
}

private struct AwardSeasonRead: Equatable {
    let history: HistoryHonorsRead
    let player: Int
}

private struct AwardSeasonDetails {
    let athlete: Athlete?
    let season: PlayerSeason?
}

extension LeagueHistoryReader {
    fileprivate func awardSeason(in game: Career, player: Int, year: Int) -> AwardSeasonDetails? {
        guard !Task.isCancelled else { return nil }
        let athlete = game.currentPersonnel(for: player)?.player ?? game.retirees?.first { $0.id == player }?.athlete
        let season = game.priorSeasons(player).first { $0.year == year }
        return AwardSeasonDetails(athlete: athlete, season: season)
    }
}

struct AwardSeasonFile: View {
    let game: Career
    let year: Int
    let title: String
    let playerID: Int
    let name: String
    @State private var loaded: (request: AwardSeasonRead, details: AwardSeasonDetails)?

    var body: some View {
        let request = AwardSeasonRead(history: HistoryHonorsRead(game, season: year), player: playerID)
        let details = loaded.flatMap { $0.request == request ? $0.details : nil }
        let player = details?.athlete
        List {
            Section(title) {
                if let season = details?.season {
                    let lines = game.seasonStatLines(season, at: player?.position)
                    Text(lines[0]).font(.headline)
                    Text(lines[1]).accessibilityIdentifier("award-season-stats")
                    StatLineTables(line: season.line, position: season.position ?? player?.position, rowName: String(year))
                    ForEach(Array(lines.dropFirst(2)), id: \.self) { Text($0).font(.subheadline) }
                    let facts = season.line.supportingFacts(at: season.position ?? player?.position)
                    if !facts.isEmpty {
                        DisclosureGroup("More statistics") {
                            ForEach(facts, id: \.self) { Text($0) }
                        }
                    }
                } else if details != nil {
                    Text("\(String(year)) · Season statistics unavailable").foregroundStyle(.secondary)
                } else {
                    ProgressView("Loading season statistics…")
                }
            }
            if let player {
                NavigationLink("Career player card") { AthleteCard(athlete: player, line: nil) }
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let details = await LeagueHistoryReader.shared.awardSeason(in: game, player: playerID, year: year),
                  !Task.isCancelled else { return }
            loaded = (request, details)
        }
        .navigationTitle(name)
    }
}
