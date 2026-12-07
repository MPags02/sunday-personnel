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

private struct HistoryHonorsRead: Equatable {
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

struct LeagueHistoryRoom: View {
    @EnvironmentObject var store: FrontOffice
    @State private var honors: (request: HistoryHonorsRead, seasons: [Int])?

    var body: some View {
        let request = store.career.map { HistoryHonorsRead($0) }
        let honorYears = honors.flatMap { $0.request == request ? $0.seasons : nil } ?? []
        List {
            if let game = store.career {
                Section("Championships") {
                    if let latest = game.history.last {
                        SeasonHistoryLink(game: game, season: latest)
                        if game.history.count > 1 {
                            NavigationLink("All seasons") { ChampionshipIndex(game: game) }
                        }
                    } else {
                        Text("The first championship is still ahead.")
                    }
                }
                NavigationLink("Season stats") { SeasonStatsRoom(game: game) }
                NavigationLink("League leaders") { LeagueLeaders(game: game) }
                HonorsHistoryLinks(game: game, seasons: honorYears)
                if let honors = game.honors, !honors.isEmpty {
                    NavigationLink("Award winners") {
                        List(honors.reversed()) { award in
                            Section(String(award.year)) {
                                SeasonAwardRows(game: game, award: award)
                            }
                        }
                        .navigationTitle("Award winners")
                    }
                }
                if game.staffOffice?.jobs.isEmpty == false {
                    NavigationLink("GM career") {
                        let history = game.gmHistory
                        List {
                            ForEach(history.tenures) { tenure in
                                NavigationLink {
                                    List(tenure.events, id: \.self) { Text($0) }
                                        .navigationTitle(game.clubs[tenure.club].name)
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(game.clubs[tenure.club].name).font(.headline)
                                        Text("\(tenure.years) · Regular season \(tenure.regularSeason)").font(.subheadline)
                                        if let titles = tenure.championships { Text(titles).font(.caption) }
                                    }
                                }
                            }
                            ForEach(Array(history.otherEvents.enumerated()), id: \.offset) { _, event in Text(event) }
                        }.navigationTitle("GM career")
                    }
                }
                if let seasons = game.market?.transactionYears, !seasons.isEmpty {
                    NavigationLink("Transaction history") {
                        List(seasons.sorted(by: >), id: \.self) { year in
                            NavigationLink(String(year)) { TransactionHistoryRoom(game: game, year: year) }
                        }.navigationTitle("Transactions")
                    }
                }
                if let changes = game.staffOffice?.appointments, !changes.isEmpty {
                    NavigationLink("Coaching history") {
                        List(Array(changes.reversed().enumerated()), id: \.offset) { _, move in
                            VStack(alignment: .leading) {
                                Text("\(move.name) · \(move.jobTitle)").font(.headline)
                                Text("\(String(move.year)) · \(game.clubs[move.club].name)")
                                if let source = move.previousClub, source != move.club {
                                    Text("Joined from \(game.clubs[source].name)").font(.caption)
                                }
                                if let mentor = move.mentor { Text("Previously on \(mentor)’s staff").font(.caption) }
                            }
                        }.navigationTitle("Coaching history")
                    }
                }
                if game.filmArchive?.isEmpty == false {
                    NavigationLink("Archived game film") { FilmIndex(game: game) }
                }
                if game.retirees?.isEmpty == false {
                    NavigationLink("Retired players") { RetirementDirectoryRoom(game: game) }
                }
            }
        }
        .task(id: request) {
            guard let request, let game = store.career, honors?.request != request,
                  let seasons = await LeagueHistoryReader.shared.honorYears(in: game), !Task.isCancelled else { return }
            honors = (request, seasons)
        }
        .navigationTitle("League history")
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

private struct TransactionHistoryRoom: View {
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

private struct RetirementDirectoryRoom: View {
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

private struct ChampionshipIndex: View {
    let game: Career
    @State private var query = ""

    var body: some View {
        let seasons = game.history.reversed().filter { season in
            query.isEmpty || String(season.year).contains(query)
                || game.clubs[season.champion].name.localizedCaseInsensitiveContains(query)
                || game.clubs[season.runnerUp].name.localizedCaseInsensitiveContains(query)
        }
        List {
            if seasons.isEmpty { ContentUnavailableView.search(text: query) }
            ForEach(seasons) { season in SeasonHistoryLink(game: game, season: season) }
        }
        .navigationTitle("All seasons")
        .searchable(text: $query, prompt: "Year or finalist")
    }
}

private struct SeasonHistoryLink: View {
    let game: Career
    let season: SeasonFinish
    @State private var honors: (request: HistoryHonorsRead, available: Bool)?

    var body: some View {
        let request = HistoryHonorsRead(game, season: season.year)
        NavigationLink {
            List {
                NavigationLink("Season stats") { SeasonStatsRoom(game: game, startingYear: season.year) }
                NavigationLink("League leaders") { LeagueLeaders(game: game, startingYear: season.year) }
                let playoffs = game.recordedPlayoffGames(in: season.year)
                if !playoffs.isEmpty {
                    NavigationLink("Playoff results") {
                        HistoricalPlayoffsRoom(game: game, year: season.year, results: playoffs)
                    }
                }
                if let final = game.filmArchive?.last(where: { $0.year == season.year && $0.week == 22 }) {
                    NavigationLink("Championship film") { ArchivedGameRoom(game: game, entry: final) }
                }
                if let award = game.honors?.first(where: { $0.year == season.year }) {
                    Section("Awards") { SeasonAwardRows(game: game, award: award) }
                }
                if let honors, honors.request == request, honors.available {
                    NavigationLink("All-Pro and Pro Bowl") { SeasonHonorsRoom(game: game, year: season.year) }
                }
                ForEach(0..<8) { division in
                    let conference = division < 4 ? "Continental" : "Federation"
                    let region = ["North","East","South","West"][division % 4]
                    Section(conference + " · " + region) {
                        ForEach(Standings.ranked(season.standings.filter { $0.id / 4 == division }, table: season.standings)) { row in
                            LabeledContent(game.clubs[row.id].name, value: row.label)
                        }
                    }
                }
            }
            .task(id: request) {
                guard honors?.request != request else { return }
                guard let available = await LeagueHistoryReader.shared.hasHonors(in: game, year: season.year),
                      !Task.isCancelled else { return }
                honors = (request, available)
            }
            .navigationTitle("\(String(season.year)) season")
        } label: {
            VStack(alignment: .leading) {
                Text("\(String(season.year)) · \(game.clubs[season.champion].name)").font(.headline)
                Text("Runner-up · \(game.clubs[season.runnerUp].name)").foregroundStyle(.secondary)
            }
        }.accessibilityIdentifier("season-history-\(season.year)")
    }
}

private struct SeasonAwardRows: View {
    let game: Career
    let award: LeagueHonors
    var body: some View {
        ForEach(award.recipients, id: \.award) { win in
            let label = win.award == "Most valuable player" ? "MVP" : win.award
            if win.player >= 0 {
                NavigationLink {
                    AwardSeasonFile(game: game, year: award.year, title: win.award, playerID: win.player, name: win.name)
                } label: {
                    LabeledContent(label, value: win.name)
                }.accessibilityIdentifier("season-award-\(win.award)-\(award.year)")
            } else {
                LabeledContent(label, value: win.name)
            }
        }
    }
}

private struct HistoricalPlayoffsRoom: View {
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

private struct AwardSeasonFile: View {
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
