import SwiftUI

struct StaffRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    var body: some View {
        List {
            if let career = store.career, let office = career.staffOffice {
                let former = office.candidates.filter { office.returningRole(for: $0, at: club) != nil }
                Section("Football operations") {
                    if former.count == 1, let person = former.first,
                       let role = office.returningRole(for: person, at: club) {
                        returnLink(person, role: role)
                    } else if former.count > 1 {
                        NavigationLink {
                            List(former) { person in
                                if let role = office.returningRole(for: person, at: club) {
                                    returnLink(person, role: role)
                                }
                            }
                            .navigationTitle("Former coordinators")
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            LabeledContent("Former coordinators", value: "\(former.count)")
                        }
                        .accessibilityIdentifier("former-coordinators")
                    }
                    let payroll = office.staffs[club].reduce(0) { $0 + $1.salary }
                    LabeledContent("Owner's budget", value: money(office.budgets[club]))
                    LabeledContent("Staff payroll", value: money(payroll))
                    LabeledContent("Budget room", value: money(office.budgets[club] - payroll))
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("staff-budget-room")
                }
                ForEach(office.staffs[club]) { member in
                    if let job = career.actingCoordinatorJobs.first(where: { $0.interim == member.id }) {
                        CoordinatorOpeningLink(game: career, job: job)
                    } else {
                        NavigationLink {
                            StaffSearch(club: club, role: member.role)
                        } label: {
                            StaffFigureRow(name: member.name, detail: member.role.rawValue, salary: member.salary,
                                           wins: member.wins, games: member.games, ratings: member.ratingFigures)
                        }
                        .accessibilityIdentifier("staff-member-\(member.id)")
                    }
                }
            }
        }.navigationTitle("Staff").navigationBarTitleDisplayMode(.inline)
    }

    private func returnLink(_ person: StaffMember, role: StaffRole) -> some View {
        NavigationLink {
            StaffHireReview(person: person, route: .available(person.id, as: role))
        } label: {
            VStack(alignment: .leading) {
                Text(person.name).font(.headline)
                Text("Former \(role.rawValue.lowercased()) · \(money(person.salary(as: role)))/yr")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("returning-coordinator-\(person.id)")
    }
}

struct CoordinatorOpeningLink: View {
    let game: Career
    let job: ActingCoordinator
    var body: some View {
        NavigationLink {
            StaffSearch(club: job.club, role: job.role)
        } label: {
            VStack(alignment: .leading) {
                Text("\(job.abbreviation) opening").font(.headline)
                Text(job.departure(in: game)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct StaffSearch: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    let role: StaffRole
    var body: some View {
        List {
            if let career = store.career, let front = career.staffOffice,
               let incumbent = career.staffMember(role, club: club) {
                let job = career.actingCoordinatorJobs.first { $0.role == role }
                Section(job == nil ? "Under contract" : "Interim appointment") {
                    if let job, let acting = front.staffs[club].first(where: { $0.id == job.interim }) {
                        Text(job.coverage(in: career))
                        NavigationLink("Review permanent appointment") {
                            StaffHireReview(person: acting, route: .confirmActing(acting.id, as: role))
                        }
                    } else {
                        Text(incumbent.name).font(.title2.bold())
                    }
                    Text(career.staffProfile(for: incumbent, at: club))
                    Text(incumbent.recordSummary).font(.caption).foregroundStyle(.secondary)
                    LabeledContent("Salary", value: money(incumbent.salary))
                    DefensiveCallHistory(records: career.recordedDefense(for: incumbent))
                    if let mentor = incumbent.mentor { Text("Previously worked under \(mentor).") }
                }
                if role == .head {
                    Section("Internal promotions") {
                        ForEach(front.staffs[club].filter { [.offense,.defense,.special].contains($0.role) }) { assistant in
                            NavigationLink(assistant.name) {
                                StaffHireReview(person: assistant, route: .promotion(assistant.id, from: club))
                            }
                        }
                    }
                    if [.retention,.freeAgency,.draft,.camp].contains(career.market?.phase ?? .season) {
                        NavigationLink("Interview other clubs’ coordinators") {
                            List {
                                ForEach(career.clubs.filter { $0.id != club }) { other in
                                    Section(other.name) {
                                        ForEach(front.staffs[other.id].filter { [.offense,.defense,.special].contains($0.role) }) { coach in
                                            NavigationLink {
                                                StaffHireReview(person: coach, route: .promotion(coach.id, from: other.id))
                                            } label: {
                                                VStack(alignment: .leading) {
                                                    Text(coach.name).font(.headline)
                                                    Text("\(coach.role.rawValue) · \(coach.recordSummary)")
                                                }
                                            }
                                        }
                                    }
                                }
                            }.navigationTitle("Coach interviews").navigationBarTitleDisplayMode(.inline)
                        }
                    }
                }
                Section("Available candidates") {
                    if role == .head {
                        NavigationLink("Interview available coordinators") {
                            List {
                                ForEach(front.candidates.filter { $0.role != .head }) { person in
                                    let route = StaffHireRoute.available(person.id, as: .head)
                                    if let preview = career.previewStaffHire(route) {
                                        NavigationLink {
                                            StaffHireReview(person: person, route: route)
                                        } label: {
                                            VStack(alignment: .leading) {
                                                Text(person.name)
                                                Text("\(person.role.rawValue) · \(money(preview.hire.salary))/yr as head coach")
                                                    .font(.caption).foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }.navigationTitle("Available coordinators").navigationBarTitleDisplayMode(.inline)
                        }
                    }
                    ForEach(front.coordinatorCandidates(for: role, at: club)) { candidate in
                        NavigationLink {
                            StaffHireReview(person: candidate, route: .available(candidate.id, as: role))
                        } label: {
                            StaffFigureRow(name: candidate.name,
                                           detail: candidate.role == role ? candidate.jobProfile : "Former \(role.rawValue.lowercased()) here",
                                           salary: candidate.salary(as: role), wins: candidate.wins, games: candidate.games,
                                           ratings: candidate.ratingFigures)
                        }
                    }
                }
            }
        }.navigationTitle(role.rawValue).navigationBarTitleDisplayMode(.inline)
    }

}

/// A coach as a row of figures (#460): name and job on the left, yearly salary and his regular-season wins
/// out of games on staff on the right. At accessibility text sizes the figures move under the name.
private struct StaffFigureRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let name, detail: String
    let salary, wins, games: Int
    /// Teaching, adaptability and evaluation, the three ratings that set a coach's salary.
    let ratings: String

    var body: some View {
        let record = games == 0 ? "No games" : "\(wins) W in \(games) G"
        let title = VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: name).font(.headline).foregroundStyle(Color.primary)
            Text(verbatim: detail).font(.subheadline).foregroundStyle(Color.secondary)
            Text(verbatim: ratings).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color.primary)
        }
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    title
                    Text(verbatim: "\(money(salary))/yr · \(record)").font(.subheadline).foregroundStyle(Color.primary)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(verbatim: money(salary)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        Text(verbatim: record).font(.caption).foregroundStyle(Color.secondary)
                    }
                    .monospacedDigit().fixedSize()
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(name), \(detail), \(ratings)"))
        .accessibilityValue(Text(verbatim: "Salary \(money(salary)) a year, " + (games == 0 ? "no games on staff" : "\(wins) wins in \(games) games on staff")))
    }
}

private extension StaffMember {
    var ratingFigures: String { "Teach \(teaching)\u{00A0}· Adapt \(adaptation)\u{00A0}· Eval \(evaluation)" }
}

private struct StaffHireReview: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let person: StaffMember
    let route: StaffHireRoute
    private var appointed: Bool {
        guard let game = store.career, let club = game.userClub else { return false }
        if case .confirmActing = route, game.actingCoordinatorJobs.contains(where: { $0.interim == person.id }) { return false }
        return game.staffMember(route.role, club: club)?.id == person.id
    }

    var body: some View {
        List {
            if let game = store.career, let preview = game.previewStaffHire(route) {
                Section("Appointment") {
                    if case .available = route, person.role == .head, route.role != .head,
                       let club = game.userClub, let incumbent = game.staffMember(route.role, club: club) {
                        Text("Replaces \(incumbent.name)")
                    }
                    LabeledContent("Teaching", value: String(person.teaching))
                    LabeledContent("Adaptability", value: String(person.adaptation))
                    LabeledContent("Evaluation", value: String(person.evaluation))
                    LabeledContent("Salary", value: money(preview.hire.salary) + "/yr")
                    LabeledContent("Payroll change", value: preview.change == 0 ? "None" : (preview.change > 0 ? "+" : "−") + money(abs(preview.change)))
                    LabeledContent("Budget room after", value: money(preview.budget - preview.payroll))
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("staff-hire-room-after")
                    ForEach(Array(preview.summary.dropFirst(2)), id: \.self) { Text($0) }
                    Button("Appoint \(person.name)") {
                        store.edit { try $0.fillStaffJob(route) }
                    }.disabled(!preview.canHire)
                }
                Section(person.role == .head && route.role != .head ? "Most recent job" : "Current job") {
                    if let job = game.actingCoordinatorJobs.first(where: { $0.interim == person.id }) {
                        Text(job.coverage(in: game))
                    } else {
                        Text(person.role.rawValue)
                        Text(person.jobProfile)
                    }
                    Text(person.recordSummary)
                    DefensiveCallHistory(records: game.recordedDefense(for: person))
                }
            } else {
                Text("This appointment is unavailable.")
            }
        }
        .navigationTitle(person.name).navigationBarTitleDisplayMode(.inline)
        .onChange(of: appointed) { _, installed in if installed { dismiss() } }
    }
}

private struct DefensiveCallHistory: View {
    let records: [String]

    var body: some View {
        if !records.isEmpty {
            DisclosureGroup("Defensive calls") {
                ForEach(records, id: \.self) { Text($0) }
            }
        }
    }
}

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
                        .navigationTitle("Award winners").navigationBarTitleDisplayMode(.inline)
                    }
                }
                if game.staffOffice?.jobs.isEmpty == false {
                    NavigationLink("GM career") {
                        let history = game.gmHistory
                        List {
                            ForEach(history.tenures) { tenure in
                                NavigationLink {
                                    List(tenure.events, id: \.self) { Text($0) }
                                        .navigationTitle(game.clubs[tenure.club].name).navigationBarTitleDisplayMode(.inline)
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(game.clubs[tenure.club].name).font(.headline)
                                        Text("\(tenure.years) · Regular season \(tenure.regularSeason)").font(.subheadline)
                                        if let titles = tenure.championships { Text(titles).font(.caption) }
                                    }
                                }
                            }
                            ForEach(Array(history.otherEvents.enumerated()), id: \.offset) { _, event in Text(event) }
                        }.navigationTitle("GM career").navigationBarTitleDisplayMode(.inline)
                    }
                }
                if let seasons = game.market?.transactionYears, !seasons.isEmpty {
                    NavigationLink("Transaction history") {
                        List(seasons.sorted(by: >), id: \.self) { year in
                            NavigationLink(String(year)) { TransactionHistoryRoom(game: game, year: year) }
                        }.navigationTitle("Transactions").navigationBarTitleDisplayMode(.inline)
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
                        }.navigationTitle("Coaching history").navigationBarTitleDisplayMode(.inline)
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
        .navigationTitle("League history").navigationBarTitleDisplayMode(.inline)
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
        .navigationTitle("Retired players").navigationBarTitleDisplayMode(.inline)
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
        .navigationTitle("All seasons").navigationBarTitleDisplayMode(.inline)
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
            .navigationTitle("\(String(season.year)) season").navigationBarTitleDisplayMode(.inline)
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
        }.navigationTitle("\(String(year)) playoff results").navigationBarTitleDisplayMode(.inline)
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
        .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
    }
}
