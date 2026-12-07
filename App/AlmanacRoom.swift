import SwiftUI

/// The League almanac (#487): the season recap, awards, records, the Hall of Fame and league history as five
/// tabs of tables, in place of a list of links.
enum AlmanacTab: String, CaseIterable, Identifiable {
    case recap = "Recap", awards = "Awards", records = "Records", hall = "Hall", history = "History"
    var id: String { rawValue }
}

struct LeagueHistoryRoom: View {
    @EnvironmentObject var store: FrontOffice
    @State private var tab: AlmanacTab?

    var body: some View {
        if let game = store.career {
            let shown = tab ?? (game.history.isEmpty ? AlmanacTab.history : AlmanacTab.recap)
            VStack(spacing: 0) {
                Picker("Almanac section", selection: Binding(get: { shown }, set: { tab = $0 })) {
                    ForEach(AlmanacTab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("almanac-tabs")
                .padding(.horizontal, 16).padding(.vertical, 8)
                switch shown {
                case .recap: AlmanacRecapTab(game: game)
                case .awards: AlmanacAwardsTab(game: game)
                case .records: RecordBookRoom(game: game, embedded: true)
                case .hall: HallOfFameRoom(game: game)
                case .history: AlmanacHistoryTab(game: game)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("League almanac")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct AlmanacRecapTab: View {
    let game: Career

    var body: some View {
        if let latest = game.history.last {
            SeasonRecapRoom(game: game, season: latest, embedded: true)
        } else {
            ContentUnavailableView("No season on file yet", systemImage: "trophy",
                                   description: Text("The recap appears when the first season ends."))
        }
    }
}

private struct AlmanacAwardsTab: View {
    let game: Career
    @State private var year: Int?

    var body: some View {
        let years = Array(game.history.map(\.year).reversed())
        if let shown = year.flatMap({ years.contains($0) ? $0 : nil }) ?? years.first {
            SeasonHonorsRoom(game: game, year: shown, years: years, pick: { year = $0 })
        } else {
            ContentUnavailableView("No awards yet", systemImage: "rosette",
                                   description: Text("Awards are voted when a season ends."))
        }
    }
}

/// What a season recap reads off the main thread: the club's stat leaders, rating moves and the overalls to show.
private struct RecapData {
    let leaders: [ClubStatLeader]
    let moves: [RatingMove]
    let honors: Bool
    let people: AlmanacPeople
}

extension LeagueHistoryReader {
    fileprivate func recap(in game: Career, year: Int) -> RecapData? {
        guard !Task.isCancelled else { return nil }
        var leaders: [ClubStatLeader] = []
        var moves: [RatingMove] = []
        if let club = game.userClub {
            guard let found = try? game.clubStatLeaders(club: club, year: year,
                                                        checkingCancellation: { try Task.checkCancellation() }) else { return nil }
            leaders = found
            if game.history.last?.year == year { moves = game.ratingMoves(club: club, year: year) }
        }
        guard !Task.isCancelled,
              let honors = try? game.hasSeasonHonors(year: year, checkingCancellation: { try Task.checkCancellation() })
        else { return nil }
        let winners = game.honors?.first(where: { $0.year == year })?.recipients.map(\.player) ?? []
        let people = almanacPeople(in: game, players: leaders.map(\.row.id) + moves.map(\.player) + winners)
        return Task.isCancelled ? nil : RecapData(leaders: leaders, moves: moves, honors: honors, people: people)
    }
}

/// One closed season: the champion, the GM's club, its leaders and the awards. The almanac opens on the latest
/// one, and each row of the champions table opens its own.
struct SeasonRecapRoom: View {
    let game: Career
    let season: SeasonFinish
    var embedded = false
    @State private var loaded: (request: HistoryHonorsRead, data: RecapData)?

    var body: some View {
        let request = HistoryHonorsRead(game, season: season.year)
        let data = loaded.flatMap { $0.request == request ? $0.data : nil }
        let playoffs = game.recordedPlayoffGames(in: season.year)
        List {
            Section {
                ChampionCard(game: game, season: season, decider: playoffs.first(where: { $0.result.week == 22 })?.result)
                if let film = game.filmArchive?.last(where: { $0.year == season.year && $0.week == 22 }) {
                    NavigationLink("Championship film") { ArchivedGameRoom(game: game, entry: film) }
                }
                if !playoffs.isEmpty {
                    NavigationLink("Playoff results") {
                        HistoricalPlayoffsRoom(game: game, year: season.year, results: playoffs)
                    }
                }
                NavigationLink("League leaders") { LeagueLeaders(game: game, startingYear: season.year) }
                NavigationLink("Season stats") { SeasonStatsRoom(game: game, startingYear: season.year) }
            }
            if let club = game.userClub, let row = season.standings.first(where: { $0.id == club }) {
                Section("Your season") {
                    ClubSeasonCard(game: game, season: season, club: club, row: row,
                                   games: playoffs.map(\.result).filter { $0.home == club || $0.away == club })
                }
                Section {
                    if let data {
                        if data.leaders.isEmpty { Text("No statistics on file for this club.").foregroundStyle(Color.secondary) }
                        ForEach(data.leaders) { leader in
                            HonoreeLink(game: game, player: leader.row.id) {
                                AlmanacPlayerRow(game: game, player: leader.row.id, club: club, name: leader.row.name,
                                                 detail: (leader.row.position.map { $0.rawValue + " · " } ?? "") + leader.title,
                                                 chip: data.people.chips[leader.row.id]) {
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text(verbatim: leader.column.text(leader.row.line)).font(.subheadline.weight(.bold))
                                            .monospacedDigit().foregroundStyle(Color.primary)
                                        Text(verbatim: "\(almanacOrdinal(leader.rank)) in league").font(.caption2)
                                            .foregroundStyle(leader.rank <= 3 ? AlmanacInk.gold : Color.secondary)
                                    }
                                    .frame(minWidth: 72, alignment: .trailing)
                                }
                            }
                            .accessibilityIdentifier("recap-leader-\(leader.id)")
                        }
                    } else {
                        ProgressView("Loading team leaders…")
                    }
                } header: {
                    Text("Team leaders")
                }
                if let data, !data.moves.isEmpty {
                    Section {
                        ForEach(data.moves) { move in
                            HonoreeLink(game: game, player: move.player) {
                                AlmanacPlayerRow(game: game, player: move.player, club: club, name: move.name,
                                                 detail: "\(move.position.rawValue) · Age \(move.age)") {
                                    Text(verbatim: String(move.before)).font(.subheadline).monospacedDigit()
                                        .foregroundStyle(Color.secondary).frame(width: 28, alignment: .trailing)
                                    RatingChip(range: String(move.after))
                                    Text(verbatim: (move.change > 0 ? "+" : "") + String(move.change))
                                        .font(.subheadline.weight(.bold)).monospacedDigit()
                                        .foregroundStyle(move.change > 0 ? Color("PitchAccent") : AlmanacInk.loss)
                                        .frame(width: 34, alignment: .trailing)
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(verbatim: "\(move.name), \(move.position.rawValue), overall \(move.before) to \(move.after)"))
                            }
                        }
                    } header: {
                        HStack(spacing: 8) {
                            Text("Biggest movers")
                            Spacer()
                            AlmanacLabel(text: "Was")
                            AlmanacLabel(text: "Now").frame(width: 40)
                            AlmanacLabel(text: "Chg").frame(width: 34, alignment: .trailing)
                        }
                    }
                }
            }
            if let award = game.honors?.first(where: { $0.year == season.year }) {
                Section("Awards") {
                    SeasonAwardRows(game: game, award: award, people: data?.people ?? .none)
                    if data?.honors == true {
                        NavigationLink("All-Pro and Pro Bowl") { SeasonHonorsRoom(game: game, year: season.year) }
                    }
                }
            }
            ForEach(0..<8, id: \.self) { division in
                let conference = division < 4 ? "Continental" : "Federation"
                let region = ["North", "East", "South", "West"][division % 4]
                Section(conference + " · " + region) {
                    ForEach(Standings.ranked(season.standings.filter { $0.id / 4 == division }, table: season.standings)) { row in
                        HStack(spacing: 8) {
                            ClubCrest(club: row.id).frame(width: 22, height: 22)
                            Text(verbatim: game.clubs[row.id].name)
                                .fontWeight(row.id == game.userClub ? .bold : .regular)
                            Spacer(minLength: 4)
                            Text(verbatim: row.label).monospacedDigit().foregroundStyle(Color.secondary)
                            Text(verbatim: String(row.pointsFor - row.pointsAgainst)).font(.caption).monospacedDigit()
                                .foregroundStyle(Color.secondary).frame(width: 40, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "\(game.clubs[row.id].name), \(row.label)"))
                    }
                }
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let data = await LeagueHistoryReader.shared.recap(in: game, year: season.year),
                  !Task.isCancelled else { return }
            loaded = (request, data)
        }
        .modifier(AlmanacTitle(title: embedded ? nil : "\(String(season.year)) season"))
    }
}

private struct ChampionCard: View {
    let game: Career
    let season: SeasonFinish
    let decider: (any GameBookFixture)?

    var body: some View {
        let record = season.standings.first(where: { $0.id == season.champion })?.label
        let titles = game.clubChampionships(season.champion).filter { $0 <= season.year }.count
        let facts: [String?] = [record, titles > 1 ? "\(almanacOrdinal(titles)) title" : nil,
                                "over \(almanacShortClub(game, season.runnerUp))"]
        HStack(spacing: 12) {
            ClubCrest(club: season.champion).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(String(season.year)) CHAMPIONS").font(.caption2.weight(.bold)).foregroundStyle(AlmanacInk.gold)
                Text(verbatim: game.clubs[season.champion].name).font(.system(.title3, design: .serif).bold())
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(verbatim: facts.compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            if let decider {
                let won = decider.home == season.champion ? decider.homePoints : decider.awayPoints
                let lost = decider.home == season.champion ? decider.awayPoints : decider.homePoints
                Text(verbatim: "\(won)–\(lost)").font(.system(.title2, design: .serif).bold()).monospacedDigit()
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recap-champion")
    }
}

private struct ClubSeasonCard: View {
    let game: Career
    let season: SeasonFinish
    let club: Int
    let row: TeamStanding
    let games: [any GameBookFixture]

    var body: some View {
        let division = Standings.ranked(season.standings.filter { $0.id / 4 == club / 4 }, table: season.standings)
        let place = (division.firstIndex(where: { $0.id == club }) ?? 0) + 1
        let finish = game.playoffResult(for: club, in: season)
        let scored = season.standings.filter { $0.pointsFor > row.pointsFor }.count + 1
        let allowed = season.standings.filter { $0.pointsAgainst < row.pointsAgainst }.count + 1
        let previous = game.history.last(where: { $0.year == season.year - 1 })?.standings.first(where: { $0.id == club })
        HStack(spacing: 12) {
            ClubCrest(club: club).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: game.clubs[club].name).font(.system(.headline, design: .serif)).lineLimit(1).minimumScaleFactor(0.7)
                Text(verbatim: finish.result).font(.caption)
                    .foregroundStyle(season.champion == club ? AlmanacInk.gold : Color.secondary)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: row.label).font(.system(.title2, design: .serif).bold()).monospacedDigit()
                if let previous, previous.wins != row.wins {
                    let change = row.wins - previous.wins
                    Text(verbatim: "\(change > 0 ? "+" : "")\(change) wins").font(.caption2.weight(.bold)).monospacedDigit()
                        .foregroundStyle(change > 0 ? Color("PitchAccent") : AlmanacInk.loss)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recap-club-season")
        HStack(spacing: 6) {
            AlmanacTile(label: "Division", value: almanacOrdinal(place))
            AlmanacTile(label: "Seed", value: finish.seed.map(String.init) ?? "–")
            AlmanacTile(label: "Points", value: String(row.pointsFor), detail: "\(almanacOrdinal(scored)) of \(season.standings.count)")
            AlmanacTile(label: "Allowed", value: String(row.pointsAgainst), detail: "\(almanacOrdinal(allowed)) of \(season.standings.count)")
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        ForEach(Array(games.sorted { $0.week < $1.week }.enumerated()), id: \.offset) { _, match in
            let hosting = match.home == club
            let own = hosting ? match.homePoints : match.awayPoints
            let other = hosting ? match.awayPoints : match.homePoints
            HStack(spacing: 8) {
                Text(verbatim: Career.weekName(match.week)).font(.caption).foregroundStyle(Color.secondary)
                    .frame(width: 96, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                Text(verbatim: "\(hosting ? "vs." : "at") \(almanacShortClub(game, hosting ? match.away : match.home))")
                    .font(.subheadline).lineLimit(1)
                Spacer(minLength: 4)
                Text(verbatim: own > other ? "W" : (own < other ? "L" : "T")).font(.subheadline.weight(.bold))
                    .foregroundStyle(own > other ? Color("PitchAccent") : AlmanacInk.loss)
                Text(verbatim: "\(own)–\(other)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    .frame(width: 52, alignment: .trailing)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// A season's award winners as rows with a face, the award and the GM's club's overall for the winner.
struct SeasonAwardRows: View {
    let game: Career
    let award: LeagueHonors
    var people: AlmanacPeople = .none

    var body: some View {
        ForEach(award.recipients, id: \.award) { win in
            let label = win.award == "Most valuable player" ? "MVP" : win.award
            if win.player >= 0 {
                NavigationLink {
                    AwardSeasonFile(game: game, year: award.year, title: win.award, playerID: win.player, name: win.name)
                } label: {
                    AlmanacPlayerRow(game: game, player: win.player, club: people.clubs[win.player], name: win.name,
                                     detail: label, chip: people.chips[win.player]) { EmptyView() }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "\(label), \(win.name)"))
                }
                .accessibilityIdentifier("season-award-\(win.award)-\(award.year)")
            } else {
                LabeledContent(label, value: win.name)
            }
        }
    }
}

/// The History tab: every champion, titles by club and the older history rooms.
private struct AlmanacHistoryTab: View {
    let game: Career

    var body: some View {
        let seasons = Array(game.history.reversed())
        let finals = Dictionary(uniqueKeysWithValues: seasons.map { ($0.year, Self.finalScore(game, $0)) })
        let mvps = Dictionary((game.honors ?? []).map { ($0.year, $0.mvpName) }, uniquingKeysWith: { first, _ in first })
        List {
            Section {
                if seasons.isEmpty { Text("The first championship is still ahead.").foregroundStyle(Color.secondary) }
                ForEach(seasons) { season in
                    NavigationLink {
                        SeasonRecapRoom(game: game, season: season)
                    } label: {
                        HStack(spacing: 8) {
                            Text(verbatim: String(season.year)).font(.subheadline.weight(.bold)).monospacedDigit()
                                .frame(width: 42, alignment: .leading)
                            ClubCrest(club: season.champion).frame(width: 26, height: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: game.clubs[season.champion].name)
                                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                                    .foregroundStyle(season.champion == game.userClub ? AlmanacInk.gold : Color.primary)
                                    .lineLimit(1).minimumScaleFactor(0.75)
                                Text(verbatim: "over \(almanacShortClub(game, season.runnerUp))"
                                     + (mvps[season.year].map { " · MVP \($0)" } ?? ""))
                                    .font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            Spacer(minLength: 4)
                            if let score = finals[season.year] ?? nil {
                                Text(verbatim: score).font(.subheadline.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(Color.primary)
                            }
                        }
                    }
                    .accessibilityIdentifier("season-history-\(season.year)")
                }
            } header: {
                Text("Champions")
            }
            if !seasons.isEmpty {
                Section("Titles by club") {
                    let counts = Dictionary(seasons.map { ($0.champion, 1) }, uniquingKeysWith: +)
                    let most = counts.values.max() ?? 1
                    ForEach(counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }, id: \.key) { club, count in
                        HStack(spacing: 8) {
                            ClubCrest(club: club).frame(width: 22, height: 22)
                            Text(verbatim: game.clubs[club].name).font(.subheadline)
                                .fontWeight(club == game.userClub ? .bold : .regular).lineLimit(1).minimumScaleFactor(0.75)
                            Spacer(minLength: 4)
                            AlmanacBar(fraction: Double(count) / Double(most), tint: AlmanacInk.gold).frame(width: 90)
                            Text(verbatim: String(count)).font(.system(.subheadline, design: .serif).bold()).monospacedDigit()
                                .frame(width: 22, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "\(game.clubs[club].name), \(count) \(count == 1 ? "title" : "titles")"))
                    }
                }
                Section("Clubs") {
                    if let club = game.userClub {
                        NavigationLink {
                            ClubHistoryRoom(game: game, club: club)
                        } label: {
                            HStack(spacing: 8) {
                                ClubCrest(club: club).frame(width: 26, height: 26)
                                Text(verbatim: "\(game.clubs[club].name) history")
                            }
                        }
                        .accessibilityIdentifier("history-own-club")
                    }
                    NavigationLink("Club histories") { ClubHistoryIndex(game: game) }
                }
            }
            Section("More") {
                if game.staffOffice?.jobs.isEmpty == false {
                    NavigationLink("GM career") { GMCareerRoom(game: game) }
                }
                if let years = game.market?.transactionYears, !years.isEmpty {
                    NavigationLink("Transaction history") {
                        List(years.sorted(by: >), id: \.self) { year in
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
    }

    private static func finalScore(_ game: Career, _ season: SeasonFinish) -> String? {
        guard let decider = game.recordedPlayoffGames(in: season.year).first(where: { $0.result.week == 22 })?.result else { return nil }
        let won = decider.home == season.champion ? decider.homePoints : decider.awayPoints
        let lost = decider.home == season.champion ? decider.awayPoints : decider.homePoints
        return "\(won)–\(lost)"
    }
}

private struct GMCareerRoom: View {
    let game: Career

    var body: some View {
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
