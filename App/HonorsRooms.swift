import SwiftUI

/// Opens a player's card when he is still on file as a current or retired athlete.
struct HonoreeLink<Label: View>: View {
    let game: Career
    let player: Int
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink {
            HonoreeFileRoom(game: game, player: player)
        } label: {
            label()
        }
    }
}

private enum HonoreeFile {
    case athlete(Athlete)
    case history(awards: [String], seasons: [PlayerSeason])
}

private struct HonoreeFileRoom: View {
    let game: Career
    let player: Int
    @State private var loaded: (player: Int, file: HonoreeFile)?

    var body: some View {
        let file = loaded.flatMap { $0.player == player ? $0.file : nil }
        Group {
            switch file {
            case .athlete(let athlete):
                AthleteCard(athlete: athlete, line: nil)
            case .history(let awards, let seasons):
                List {
                    ForEach(awards, id: \.self) { Text($0) }
                    ForEach(seasons.reversed()) { season in
                        Text(game.seasonStatLines(season, at: season.position).joined(separator: "\n"))
                    }
                }.navigationTitle("Career file").navigationBarTitleDisplayMode(.inline)
            case nil:
                ProgressView("Loading career file…")
            }
        }
        .task(id: player) {
            guard loaded?.player != player,
                  let file = await LeagueHistoryReader.shared.honoreeFile(in: game, player: player),
                  !Task.isCancelled else { return }
            loaded = (player, file)
        }
    }
}

private func clubName(_ game: Career, _ club: Int) -> String {
    game.clubs.indices.contains(club) ? game.clubs[club].name : "Club unrecorded"
}

private struct HonorSeasonsRoom: View {
    let game: Career
    let seasons: [Int]
    var body: some View {
        List {
            Text("Chosen from each season's recorded production. Ratings never enter the vote.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(seasons, id: \.self) { season in
                NavigationLink(String(season)) { SeasonHonorsRoom(game: game, year: season) }
                    .accessibilityIdentifier("honor-season-\(season)")
            }
        }.navigationTitle("All-Pro and Pro Bowl").navigationBarTitleDisplayMode(.inline)
    }
}

struct SeasonHonorsRoom: View {
    let game: Career
    let year: Int
    @State private var team = HonorTeam.firstTeam
    @State private var ballot: (year: Int, roll: SeasonHonorRoll?)?

    var body: some View {
        List {
            Picker("Team", selection: $team) {
                Text("First team").tag(HonorTeam.firstTeam)
                Text("Second team").tag(HonorTeam.secondTeam)
                Text("Pro Bowl").tag(HonorTeam.proBowl)
            }.pickerStyle(.segmented)
            if let ballot, ballot.year == year, let roll = ballot.roll {
                ForEach(HonorSlot.allCases) { slot in
                    let picks = roll.team(team).filter { $0.slot == slot }
                    if !picks.isEmpty {
                        Section(slot.rawValue) {
                            ForEach(picks) { pick in
                                HonoreeLink(game: game, player: pick.player) {
                                    VStack(alignment: .leading) {
                                        Text(pick.name).font(.headline)
                                        Text("\(clubName(game, pick.club)) · Production \(String(format: "%.1f", pick.score))")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                .accessibilityIdentifier("season-honoree-\(pick.id)")
                            }
                        }
                    }
                }
            } else if ballot?.year != year {
                ProgressView("Loading season honors…")
            }
        }
        .task(id: year) {
            guard ballot?.year != year else { return }
            let roll = await LeagueHistoryReader.shared.seasonHonorRoll(in: game, year: year)
            guard !Task.isCancelled else { return }
            ballot = (year, roll)
        }
        .navigationTitle("\(String(year)) honors").navigationBarTitleDisplayMode(.inline)
    }
}

struct HallOfFameRoom: View {
    let game: Career
    var body: some View {
        let votes = (game.hallOfFame ?? []).reversed()
        List {
            Text("Voted each season from careers at least \(HallOfFameVote.waitingSeasons) seasons removed. Honors, titles and production only.")
                .font(.footnote).foregroundStyle(.secondary)
            if game.hallOfFamers.isEmpty { Text("No player has been inducted yet.").foregroundStyle(.secondary) }
            ForEach(Array(votes)) { vote in
                Section("Class of \(String(vote.year))") {
                    ForEach(vote.inductees) { member in
                        HonoreeLink(game: game, player: member.player) {
                            VStack(alignment: .leading) {
                                Text(member.name + (member.senior ? " · Senior" : "")).font(.headline)
                                Text("\(member.position?.rawValue ?? "") · \(clubName(game, member.club))").font(.subheadline)
                                Text(member.resume.summary).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if !vote.finalists.isEmpty {
                        NavigationLink("Vote results") { HallOfFameVoteRoom(game: game, vote: vote) }
                    }
                }
            }
        }.navigationTitle("Hall of Fame").navigationBarTitleDisplayMode(.inline)
    }
}

private struct HallOfFameVoteRoom: View {
    let game: Career
    let vote: HallOfFameClass
    var body: some View {
        let inducted = Set(vote.inductees.map(\.player))
        List(vote.finalists) { member in
            HonoreeLink(game: game, player: member.player) {
                VStack(alignment: .leading) {
                    Text("\(member.voteRank). \(member.name)").font(.headline)
                    Text("\(inducted.contains(member.player) ? "Inducted" : "Finalist") · Score \(String(format: "%.1f", member.resume.score))")
                        .font(.subheadline)
                    Text(member.resume.summary).font(.caption).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle("\(String(vote.year)) vote").navigationBarTitleDisplayMode(.inline)
    }
}

private struct RecordRead: Equatable {
    let careerID: UUID
    let year, week: Int
    let phase: LeaguePhase?
    let club: Int?

    init(_ game: Career, club: Int?) {
        careerID = game.id
        year = game.year
        week = game.week
        phase = game.market?.phase
        self.club = club
    }
}

private struct RecordSummary {
    let teams: [TeamRecordEntry]
    let coaches: [CoachRecord]
}

extension LeagueHistoryReader {
    func honorYears(in game: Career) -> [Int]? {
        try? game.honorSeasons(checkingCancellation: { try Task.checkCancellation() })
    }

    func hasHonors(in game: Career, year: Int) -> Bool? {
        try? game.hasSeasonHonors(year: year, checkingCancellation: { try Task.checkCancellation() })
    }

    func playerAwards(in game: Career, player: Int) -> [String]? {
        try? game.awardHistory(for: player, checkingCancellation: { try Task.checkCancellation() })
    }

    fileprivate func honoreeFile(in game: Career, player: Int) -> HonoreeFile? {
        guard !Task.isCancelled else { return nil }
        if let athlete = game.currentPersonnel(for: player)?.player ?? game.retirees?.last(where: { $0.id == player })?.athlete {
            return .athlete(athlete)
        }
        guard let awards = playerAwards(in: game, player: player),
              !Task.isCancelled else { return nil }
        return .history(awards: awards, seasons: game.priorSeasons(player))
    }

    fileprivate func seasonHonorRoll(in game: Career, year: Int) -> SeasonHonorRoll? {
        try? game.honorRoll(year: year, checkingCancellation: { try Task.checkCancellation() })
    }

    fileprivate func seasonAndCareerRecords(in game: Career, club: Int?) -> [RecordSpan: CategorizedRecords]? {
        try? game.seasonAndCareerRecords(club: club, checkingCancellation: { try Task.checkCancellation() })
    }

    fileprivate func categorizedGameRecords(in game: Career, club: Int?) -> CategorizedRecords? {
        try? game.categorizedGameRecords(club: club, checkingCancellation: { try Task.checkCancellation() })
    }

    fileprivate func recordSummary(in game: Career, club: Int?) -> RecordSummary? {
        guard let teams = try? game.teamRecords(club: club, checkingCancellation: { try Task.checkCancellation() }),
              let coaches = try? game.coachRecords(club: club, checkingCancellation: { try Task.checkCancellation() }) else { return nil }
        return RecordSummary(teams: teams, coaches: Array(coaches.prefix(10)))
    }

    fileprivate func clubCareerLeaders(in game: Career, categories: [RecordCategory], club: Int) -> [RecordCategory: RecordEntry]? {
        try? game.clubCareerLeaders(categories, club: club, checkingCancellation: { try Task.checkCancellation() })
    }
}

struct RecordBookRoom: View {
    let game: Career
    var club: Int? = nil
    @State private var span = RecordSpan.season
    @State private var category = RecordCategory.passYards
    @State private var seasonResults: (RecordRead, [RecordSpan: CategorizedRecords])?
    @State private var gameResults: (RecordRead, CategorizedRecords)?
    @State private var summaryResults: (RecordRead, RecordSummary)?

    var body: some View {
        let request = RecordRead(game, club: club)
        let seasonRequest = span == .game ? nil : request
        let gameRequest = span == .game ? request : nil
        let seasons = seasonResults.flatMap { $0.0 == request ? $0.1 : nil }
        let games = gameResults.flatMap { $0.0 == request ? $0.1 : nil }
        let records = span == .game ? games?[category] : seasons?[span]?[category]
        let summary = summaryResults.flatMap { $0.0 == request ? $0.1 : nil }
        List {
            Picker("Span", selection: $span) {
                ForEach(RecordSpan.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Picker("Category", selection: $category) {
                ForEach(RecordCategory.allCases) { Text($0.rawValue).tag($0) }
            }
            .accessibilityIdentifier("record-book-category")
            Section(span == .game ? "Regular-season games on file" : "Regular seasons on file") {
                if let records {
                    if records.isEmpty { Text("No record on file yet.").foregroundStyle(.secondary) }
                    ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                        HonoreeLink(game: game, player: record.player) {
                            let when = record.year.map { year in record.week.map { "\(String(year)) · \(Career.weekName($0))" } ?? String(year) }
                            VStack(alignment: .leading) {
                                Text("\(index + 1). \(record.name) · \(category.format(record.value))").font(.headline)
                                Text([when, record.club >= 0 ? clubName(game, record.club) : "Several clubs"].compactMap { $0 }.joined(separator: " · "))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityIdentifier("record-entry-\(span.rawValue)-\(record.id)")
                    }
                } else {
                    ProgressView("Loading player records…")
                }
            }
            if span != .game {
                Section("Team records") {
                    if let summary {
                        ForEach(summary.teams) { record in
                            VStack(alignment: .leading) {
                                Text(record.title).font(.headline)
                                Text("\(clubName(game, record.club)) · \(String(record.year)) · \(record.detail)").font(.subheadline)
                            }
                        }
                    } else {
                        ProgressView("Loading team records…")
                    }
                }
                if let summary, !summary.coaches.isEmpty {
                    Section("Head coaches") {
                        ForEach(summary.coaches) { coach in
                            VStack(alignment: .leading) {
                                Text(coach.name).font(.headline)
                                Text(coach.summary).font(.subheadline)
                            }
                        }
                    }
                }
            }
        }
        .task(id: seasonRequest) {
            guard let seasonRequest else { return }
            if seasonResults?.0 != seasonRequest {
                guard let records = await LeagueHistoryReader.shared.seasonAndCareerRecords(in: game, club: club),
                      !Task.isCancelled else { return }
                seasonResults = (seasonRequest, records)
            }
            guard summaryResults?.0 != seasonRequest,
                  let summary = await LeagueHistoryReader.shared.recordSummary(in: game, club: club),
                  !Task.isCancelled else { return }
            summaryResults = (seasonRequest, summary)
        }
        .task(id: gameRequest) {
            guard let gameRequest, gameResults?.0 != gameRequest,
                  let records = await LeagueHistoryReader.shared.categorizedGameRecords(in: game, club: club),
                  !Task.isCancelled else { return }
            gameResults = (gameRequest, records)
        }
        .navigationTitle(club.map { "\(clubName(game, $0)) records" } ?? "Record book").navigationBarTitleDisplayMode(.inline)
    }
}

struct ClubHistoryIndex: View {
    let game: Career
    var body: some View {
        List(game.clubs) { team in
            NavigationLink { ClubHistoryRoom(game: game, club: team.id) } label: {
                HStack {
                    ClubCrest(club: team.id).frame(width: 28, height: 28)
                    LabeledContent(team.name, value: "\(game.clubChampionships(team.id).count) titles")
                }
            }
            .accessibilityIdentifier("club-history-\(team.id)")
        }.navigationTitle("Club histories").navigationBarTitleDisplayMode(.inline)
    }
}

struct ClubHistoryRoom: View {
    private static let categories: [RecordCategory] = [.passYards, .rushYards, .receivingYards, .sacks, .interceptions]

    let game: Career
    let club: Int
    @State private var loadedLeaders: (RecordRead, [RecordCategory: RecordEntry])?

    var body: some View {
        let request = RecordRead(game, club: club)
        let leaders = loadedLeaders.flatMap { $0.0 == request ? $0.1 : nil }
        let titles = game.clubChampionships(club)
        List {
            Section("Championships") {
                Text(titles.isEmpty ? "No championships yet" : titles.map(String.init).joined(separator: ", "))
            }
            NavigationLink("Club record book") { RecordBookRoom(game: game, club: club) }
            Section("Seasons") {
                ForEach(game.clubSeasonHistory(club)) { season in
                    VStack(alignment: .leading) {
                        Text("\(String(season.year)) · \(season.standing.label)").font(.headline)
                        Text(season.result + (season.seed.map { " · Seed \($0)" } ?? "")).font(.subheadline)
                        if let coach = season.coach { Text("Head coach \(coach)").font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            let winners = game.clubAwardWinners(club)
            if !winners.isEmpty {
                Section("Award winners") {
                    ForEach(winners) { winner in
                        HonoreeLink(game: game, player: winner.player) {
                            LabeledContent("\(String(winner.year)) · \(winner.award)", value: winner.name)
                        }
                    }
                }
            }
            let members = game.clubHallOfFamers(club)
            if !members.isEmpty {
                Section("Hall of Famers") {
                    ForEach(members) { member in
                        HonoreeLink(game: game, player: member.player) {
                            LabeledContent(member.name, value: game.hallOfFameInduction(for: member.player).map { "Class of \(String($0))" } ?? "")
                        }
                    }
                }
            }
            Section("Career leaders") {
                if let leaders {
                    ForEach(Self.categories) { category in
                        if let leader = leaders[category] {
                            HonoreeLink(game: game, player: leader.player) {
                                LabeledContent(category.rawValue, value: "\(leader.name) · \(category.format(leader.value))")
                            }
                            .accessibilityIdentifier("club-career-leader-\(category.rawValue)")
                        }
                    }
                } else {
                    ProgressView("Loading career leaders…")
                }
            }
        }
        .task(id: request) {
            guard loadedLeaders?.0 != request,
                  let leaders = await LeagueHistoryReader.shared.clubCareerLeaders(in: game, categories: Self.categories, club: club),
                  !Task.isCancelled else { return }
            loadedLeaders = (request, leaders)
        }
        .navigationTitle("\(game.clubs[club].name) history").navigationBarTitleDisplayMode(.inline)
    }
}

/// Links into honors, the Hall of Fame, record books and club histories for the league history screen.
struct HonorsHistoryLinks: View {
    let game: Career
    let seasons: [Int]
    var body: some View {
        if !seasons.isEmpty {
            NavigationLink("All-Pro and Pro Bowl") { HonorSeasonsRoom(game: game, seasons: seasons) }
                .accessibilityIdentifier("history-honors")
        }
        if game.hallOfFame?.isEmpty == false {
            NavigationLink("Hall of Fame") { HallOfFameRoom(game: game) }
        }
        if !game.history.isEmpty {
            NavigationLink("Record book") { RecordBookRoom(game: game) }
            NavigationLink("Club histories") { ClubHistoryIndex(game: game) }
        }
    }
}
