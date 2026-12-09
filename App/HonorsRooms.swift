import SwiftUI

/// Opens a player's card when he is still on file as a current or retired athlete, or his career sheet when
/// only his record is.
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
    case history(awards: [String], seasons: [PlayerSeason], resume: HallOfFameResume)
}

struct HonoreeFileRoom: View {
    let game: Career
    let player: Int
    @State private var loaded: (player: Int, file: HonoreeFile)?

    init(game: Career, player: Int) {
        self.game = game
        self.player = player
    }

    var body: some View {
        let file = loaded.flatMap { $0.player == player ? $0.file : nil }
        Group {
            switch file {
            case .athlete(let athlete):
                AthleteCard(athlete: athlete, line: game.statistics[athlete.id])
            case .history(let awards, let seasons, let resume):
                CareerSheet(game: game, player: player, awards: awards, seasons: seasons, resume: resume)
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

/// A player known only by his record: his honors as counts, his seasons as a table, then each honor by year.
private struct CareerSheet: View {
    let game: Career
    let player: Int
    let awards: [String]
    let seasons: [PlayerSeason]
    let resume: HallOfFameResume

    var body: some View {
        let name = seasons.last(where: { $0.name != nil })?.name ?? "Player \(player)"
        let position = seasons.last(where: { $0.position != nil })?.position
        let first = seasons.first?.year, last = seasons.last?.year
        let years: String? = first.map { start in last == start || last == nil ? String(start) : "\(String(start)) to \(String(last ?? start))" }
        let facts: [String?] = [position?.rawValue, years]
        List {
            Section {
                HStack(spacing: 12) {
                    PlayerFace(career: game, player: player, club: seasons.last?.club, width: 44).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name).font(.system(.title3, design: .serif).bold())
                        Text(verbatim: facts.compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                HonorCounts(resume: resume)
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            }
            PlayerSeasonStatsSection(game: game, playerID: player, name: name, position: position, athlete: nil)
            if !awards.isEmpty {
                Section("Honors") {
                    ForEach(awards, id: \.self) { Text($0).font(.subheadline) }
                }
            }
        }
        .navigationTitle("Career file").playerFiles()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A career's honors as five counts: awards, All-Pro teams, Pro Bowls and championships.
private struct HonorCounts: View {
    let resume: HallOfFameResume

    var body: some View {
        let counts = [("Awards", resume.mvps + resume.defenders), ("AP1", resume.firstTeam), ("AP2", resume.secondTeam),
                      ("PB", resume.proBowls), ("Titles", resume.championships)]
        HStack(spacing: 6) {
            ForEach(counts, id: \.0) { label, count in
                AlmanacTile(label: label, value: count == 0 ? "–" : String(count),
                            tint: count == 0 ? Color.secondary : Palette.goldInk)
            }
        }
    }
}

private func clubName(_ game: Career, _ club: Int) -> String {
    game.clubs.indices.contains(club) ? game.clubs[club].name : "Club unrecorded"
}

private func slotLabel(_ slot: HonorSlot) -> String {
    switch slot {
    case .kickReturner: return "KR"
    case .puntReturner: return "PR"
    case .specialTeams: return "ST"
    default: return slot.rawValue
    }
}

private struct SeasonHonorsData {
    let roll: SeasonHonorRoll?
    let vote: [AwardVoteLine]
    let people: AlmanacPeople
}

/// One season's awards, most valuable player vote and All-Pro and Pro Bowl teams. Chosen from each season's
/// recorded production; ratings never enter the vote.
struct SeasonHonorsRoom: View {
    let game: Career
    let year: Int
    /// Seasons to choose from when the room sits inside the almanac.
    var years: [Int] = []
    var choose: ((Int) -> Void)? = nil
    @State private var team = HonorTeam.firstTeam
    @State private var loaded: (year: Int, data: SeasonHonorsData)?

    init(game: Career, year: Int, years: [Int] = [], pick: ((Int) -> Void)? = nil) {
        self.game = game
        self.year = year
        self.years = years
        choose = pick
    }

    var body: some View {
        let data = loaded.flatMap { $0.year == year ? $0.data : nil }
        let people = data?.people ?? .none
        let standings = game.history.first(where: { $0.year == year })?.standings ?? []
        List {
            if let choose, years.count > 1 {
                Picker("Season", selection: Binding(get: { year }, set: { choose($0) })) {
                    ForEach(years, id: \.self) { Text(verbatim: String($0)).tag($0) }
                }
                .accessibilityIdentifier("honors-season")
            }
            if let award = game.honors?.first(where: { $0.year == year }) {
                Section("Awards") { SeasonAwardRows(game: game, award: award, people: people) }
            }
            if let vote = data?.vote, !vote.isEmpty {
                Section {
                    ForEach(Array(vote.enumerated()), id: \.offset) { index, line in
                        HonoreeLink(game: game, player: line.player) {
                            AlmanacPlayerRow(game: game, player: line.player, club: line.club, name: line.name,
                                             detail: voteDetail(line, standings: standings),
                                             chip: people.chips[line.player]) {
                                AlmanacBar(fraction: line.share / 100, tint: index == 0 ? Palette.goldInk : Color("PitchAccent"))
                                    .frame(width: 44)
                                Text(verbatim: String(format: "%.0f", line.share)).font(.subheadline.weight(.bold))
                                    .monospacedDigit().foregroundStyle(Color.primary).frame(width: 30, alignment: .trailing)
                            }
                        }
                        .accessibilityIdentifier("mvp-vote-\(line.player)")
                    }
                } header: {
                    HStack {
                        Text("MVP vote")
                        Spacer()
                        AlmanacLabel(text: "Share of winner")
                    }
                }
            }
            Section {
                Picker("Team", selection: $team) {
                    Text("First team").tag(HonorTeam.firstTeam)
                    Text("Second team").tag(HonorTeam.secondTeam)
                    Text("Pro Bowl").tag(HonorTeam.proBowl)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("honors-team")
                if let data {
                    if let roll = data.roll {
                        ForEach(roll.team(team)) { pick in
                            HonoreeLink(game: game, player: pick.player) {
                                AlmanacPlayerRow(game: game, player: pick.player, club: pick.club, lead: slotLabel(pick.slot),
                                                 name: pick.name, detail: clubName(game, pick.club),
                                                 chip: people.chips[pick.player]) {
                                    Text(verbatim: String(format: "%.1f", pick.score)).font(.subheadline.weight(.semibold))
                                        .monospacedDigit().foregroundStyle(Color.primary).frame(minWidth: 40, alignment: .trailing)
                                }
                            }
                            .listRowBackground(pick.club == game.userClub ? Color("PitchAccent").opacity(0.12) : nil)
                            .accessibilityIdentifier("season-honoree-\(pick.id)")
                        }
                    } else {
                        Text("No ballot is on file for this season.").foregroundStyle(Color.secondary)
                    }
                } else {
                    ProgressView("Loading season honors…")
                }
            } header: {
                HStack {
                    Text(team.rawValue)
                    Spacer()
                    AlmanacLabel(text: "Production")
                }
            } footer: {
                Text("A filled chip is your player's rating. A dashed chip is your staff's read.")
            }
        }
        .task(id: year) {
            guard loaded?.year != year,
                  let data = await LeagueHistoryReader.shared.seasonHonors(in: game, year: year),
                  !Task.isCancelled else { return }
            loaded = (year, data)
        }
        .modifier(AlmanacTitle(title: choose == nil ? "\(String(year)) honors" : nil))
    }
}

extension SeasonHonorsRoom {
    fileprivate func voteDetail(_ line: AwardVoteLine, standings: [TeamStanding]) -> String {
        let facts: [String?] = [line.position?.rawValue, almanacShortClub(game, line.club),
                                standings.first(where: { $0.id == line.club })?.label]
        return facts.compactMap { $0 }.joined(separator: " · ")
    }
}

/// The Hall of Fame as tables: each class with its honors in columns, and the vote against the bar to get in.
struct HallOfFameRoom: View {
    let game: Career
    @State private var shownYear: Int?

    var body: some View {
        let votes = game.hallOfFame ?? []
        let members = game.hallOfFamers
        let vote = votes.last(where: { $0.year == shownYear }) ?? votes.last
        List {
            Section {
                HStack(spacing: 6) {
                    AlmanacTile(label: "Members", value: String(members.count))
                    if let club = game.userClub {
                        AlmanacTile(label: almanacShortClub(game, club), value: String(members.filter { $0.club == club }.count))
                    }
                    AlmanacTile(label: "Bar to get in", value: String(Int(HallOfFameVote.inductionBar)))
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                if votes.count > 1, let vote {
                    Picker("Class", selection: Binding(get: { vote.year }, set: { shownYear = $0 })) {
                        ForEach(Array(votes.reversed())) { Text(verbatim: String($0.year)).tag($0.year) }
                    }
                    .accessibilityIdentifier("hall-class")
                }
            } footer: {
                Text("Voted each season from careers at least \(HallOfFameVote.waitingSeasons) seasons removed. Honors, titles and production only.")
            }
            if let vote {
                Section {
                    if vote.inductees.isEmpty { Text("Nobody cleared the bar this year.").foregroundStyle(Color.secondary) }
                    ForEach(vote.inductees) { member in
                        HonoreeLink(game: game, player: member.player) { HallMemberRow(game: game, member: member) }
                            .accessibilityIdentifier("hall-member-\(member.player)")
                    }
                } header: {
                    HStack(spacing: 2) {
                        Text(verbatim: "Class of \(String(vote.year))")
                        Spacer(minLength: 4)
                        ForEach(["AWD", "AP1", "AP2", "PB", "CH"], id: \.self) {
                            AlmanacLabel(text: $0).frame(width: 26, alignment: .trailing)
                        }
                        AlmanacLabel(text: "Score").frame(width: 44, alignment: .trailing)
                    }
                } footer: {
                    Text("AWD: MVP and Defender of the year. AP1, AP2: All-Pro teams. PB: Pro Bowls. CH: championships. ST: seasons as a starter.")
                }
                if !vote.finalists.isEmpty {
                    let inducted = Set(vote.inductees.map(\.player))
                    let scale = max(vote.finalists.map(\.resume.score).max() ?? 0, HallOfFameVote.inductionBar * 1.5)
                    Section {
                        ForEach(vote.finalists) { finalist in
                            HonoreeLink(game: game, player: finalist.player) {
                                HStack(spacing: 8) {
                                    Text(verbatim: String(finalist.voteRank)).font(.caption.weight(.bold)).monospacedDigit()
                                        .foregroundStyle(Color.secondary).frame(width: 22, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(verbatim: finalist.name).font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
                                        Text(verbatim: [finalist.position?.rawValue, almanacShortClub(game, finalist.club)]
                                            .compactMap { $0 }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    AlmanacBar(fraction: finalist.resume.score / scale,
                                               tint: inducted.contains(finalist.player) ? Palette.goldInk : Color.secondary,
                                               mark: HallOfFameVote.inductionBar / scale)
                                        .frame(width: 80)
                                    Text(verbatim: String(format: "%.1f", finalist.resume.score)).font(.subheadline.weight(.bold))
                                        .monospacedDigit().foregroundStyle(Color.primary).frame(width: 46, alignment: .trailing)
                                    Text(verbatim: inducted.contains(finalist.player) ? "IN" : "").font(.caption2.weight(.bold))
                                        .foregroundStyle(Palette.goldInk).frame(width: 18, alignment: .trailing)
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(verbatim: "\(finalist.voteRank), \(finalist.name), score \(String(format: "%.1f", finalist.resume.score))\(inducted.contains(finalist.player) ? ", inducted" : "")"))
                            }
                        }
                    } header: {
                        Text("Vote")
                    } footer: {
                        Text("The mark on each bar is the score needed. Up to \(HallOfFameVote.classSize) get in each year.")
                    }
                }
            } else {
                Text("No class has been voted yet.").foregroundStyle(Color.secondary)
            }
        }
    }
}

private struct HallMemberRow: View {
    let game: Career
    let member: HallOfFameCandidate

    var body: some View {
        let resume = member.resume
        let counts = [resume.mvps + resume.defenders, resume.firstTeam, resume.secondTeam, resume.proBowls, resume.championships]
        let facts: [String?] = [member.position?.rawValue, almanacShortClub(game, member.club),
                                "ST \(resume.starterSeasons)/\(resume.seasons)", member.senior ? "Senior" : nil]
        HStack(spacing: 2) {
            PlayerFace(career: game, player: member.player, club: member.club).padding(.trailing, 6)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: member.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(verbatim: facts.compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 2)
            ForEach(Array(counts.enumerated()), id: \.offset) { _, count in
                Text(verbatim: count == 0 ? "·" : String(count)).font(.subheadline).monospacedDigit()
                    .foregroundStyle(count == 0 ? Color.secondary : Color.primary).frame(width: 26, alignment: .trailing)
            }
            Text(verbatim: String(format: "%.1f", resume.score)).font(.system(.subheadline, design: .serif).bold())
                .monospacedDigit().foregroundStyle(Palette.goldInk).frame(width: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(member.name), \(resume.summary), score \(String(format: "%.1f", resume.score))"))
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

private struct ClubHonorees {
    let winners: [ClubAwardWinner]
    let members: [HallOfFameCandidate]
}

extension LeagueHistoryReader {
    fileprivate func clubHonorees(in game: Career, club: Int) -> ClubHonorees? {
        guard let winners = try? game.clubAwardWinners(club, checkingCancellation: { try Task.checkCancellation() }),
              let members = try? game.clubHallOfFamers(club, checkingCancellation: { try Task.checkCancellation() }),
              !Task.isCancelled else { return nil }
        return ClubHonorees(winners: winners, members: members)
    }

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
        let seasons = game.priorSeasons(player)
        guard !Task.isCancelled else { return nil }
        return .history(awards: awards, seasons: seasons, resume: game.hallOfFameResume(for: player))
    }

    fileprivate func seasonHonors(in game: Career, year: Int) -> SeasonHonorsData? {
        let roll: SeasonHonorRoll? = try? game.honorRoll(year: year, checkingCancellation: { try Task.checkCancellation() })
        guard !Task.isCancelled,
              let vote = try? game.mostValuableVote(year: year, checkingCancellation: { try Task.checkCancellation() })
        else { return nil }
        let winners = game.honors?.first(where: { $0.year == year })?.recipients.map(\.player) ?? []
        let picked = roll.map { ($0.firstTeam + $0.secondTeam + $0.proBowl).map(\.player) } ?? []
        let people = almanacPeople(in: game, players: picked + vote.map(\.player) + winners)
        return Task.isCancelled ? nil : SeasonHonorsData(roll: roll, vote: vote, people: people)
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

/// The record book as tables: game, season or career marks for one statistic, each against the record, then
/// team records and head coaches. Inside the almanac it can switch between the league and the GM's club.
struct RecordBookRoom: View {
    let game: Career
    var club: Int? = nil
    var embedded = false
    @State private var span = RecordSpan.season
    @State private var category = RecordCategory.passYards
    @State private var ownClub = false
    @State private var seasonResults: (RecordRead, [RecordSpan: CategorizedRecords])?
    @State private var gameResults: (RecordRead, CategorizedRecords)?
    @State private var summaryResults: (RecordRead, RecordSummary)?
    @State private var active: (RecordRead, Set<Int>)?

    var body: some View {
        let scope = club ?? (ownClub ? game.userClub : nil)
        let request = RecordRead(game, club: scope)
        let seasonRequest = span == .game ? nil : request
        let gameRequest = span == .game ? request : nil
        let seasons = seasonResults.flatMap { $0.0 == request ? $0.1 : nil }
        let games = gameResults.flatMap { $0.0 == request ? $0.1 : nil }
        let records = span == .game ? games?[category] : seasons?[span]?[category]
        let summary = summaryResults.flatMap { $0.0 == request ? $0.1 : nil }
        let playing = active.flatMap { $0.0 == request ? $0.1 : nil } ?? []
        List {
            Section {
                Picker("Span", selection: $span) {
                    ForEach(RecordSpan.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("record-book-span")
                if club == nil, let own = game.userClub {
                    Picker("Records for", selection: $ownClub) {
                        Text("League").tag(false)
                        Text(verbatim: almanacShortClub(game, own)).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("record-book-scope")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(RecordCategory.allCases) { item in
                            let selected = item == category
                            Button { category = item } label: {
                                Text(item.rawValue).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    .padding(.horizontal, 12).frame(minHeight: 44)
                                    .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.primary)
                                    .background(selected ? Color.primary : Color(uiColor: .tertiarySystemFill),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("record-category-\(item.rawValue)")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            }
            Section {
                if let records {
                    if records.isEmpty { Text("No record on file yet.").foregroundStyle(Color.secondary) }
                    let top = records.first?.value ?? 0
                    ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                        HonoreeLink(game: game, player: record.player) {
                            let when = record.year.map { year in record.week.map { "\(String(year)) · \(Career.weekName($0))" } ?? String(year) }
                            let place = record.club >= 0 ? almanacShortClub(game, record.club) : "Several clubs"
                            let facts: [String?] = [place, when, playing.contains(record.player) ? "Active" : nil]
                            AlmanacPlayerRow(game: game, player: record.player, club: record.club >= 0 ? record.club : nil,
                                             lead: String(index + 1), name: record.name,
                                             detail: facts.compactMap { $0 }.joined(separator: " · ")) {
                                AlmanacBar(fraction: top > 0 ? record.value / top : 0,
                                           tint: record.club == game.userClub ? Color("PitchAccent") : Color.secondary)
                                    .frame(width: 44)
                                Text(verbatim: category.format(record.value)).font(.system(.subheadline, design: .serif).bold())
                                    .monospacedDigit().foregroundStyle(Color.primary).frame(minWidth: 50, alignment: .trailing)
                            }
                        }
                        .accessibilityIdentifier("record-entry-\(span.rawValue)-\(record.id)")
                    }
                } else {
                    ProgressView("Loading player records…")
                }
            } header: {
                HStack {
                    Text(span == .game ? "Regular-season games on file" : "Regular seasons on file")
                    Spacer()
                    AlmanacLabel(text: category.rawValue)
                }
            }
            if span == .career, let records, let record = records.first {
                let chasers = records.dropFirst().filter { playing.contains($0.player) }.prefix(2)
                if !chasers.isEmpty {
                    Section {
                        ForEach(Array(chasers)) { chaser in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(verbatim: chaser.name).font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color.primary)
                                    Spacer(minLength: 4)
                                    Text(verbatim: category.format(chaser.value)).font(.subheadline.weight(.bold)).monospacedDigit()
                                    Text(verbatim: "of \(category.format(record.value))").font(.caption).monospacedDigit()
                                        .foregroundStyle(Color.secondary)
                                }
                                AlmanacBar(fraction: record.value > 0 ? chaser.value / record.value : 0, tint: Palette.goldInk)
                                Text(verbatim: "\(category.format(record.value - chaser.value)) behind \(record.name)")
                                    .font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                            }
                            .contentShape(Rectangle())
                            .opensPlayerFile(.player(chaser.player))
                            .accessibilityIdentifier("record-watch-\(chaser.player)")
                        }
                    } header: {
                        Text("Record watch · active players")
                    }
                }
            }
            if span != .game {
                Section("Team records") {
                    if let summary {
                        ForEach(summary.teams) { record in
                            HStack(spacing: 8) {
                                ClubCrest(club: record.club).frame(width: 22, height: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: record.title).font(.subheadline.weight(.semibold))
                                    Text(verbatim: "\(clubName(game, record.club)) · \(String(record.year))")
                                        .font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                Spacer(minLength: 4)
                                Text(verbatim: record.detail).font(.subheadline.weight(.bold)).monospacedDigit()
                                    .multilineTextAlignment(.trailing)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } else {
                        ProgressView("Loading team records…")
                    }
                }
                if let summary, !summary.coaches.isEmpty {
                    Section {
                        ForEach(summary.coaches) { coach in
                            HStack(spacing: 4) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: coach.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                    Text(verbatim: coach.clubs.map { almanacShortClub(game, $0) }.joined(separator: ", "))
                                        .font(.caption).foregroundStyle(Color.secondary).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                Spacer(minLength: 4)
                                Text(verbatim: String(coach.seasons)).monospacedDigit().frame(width: 30, alignment: .trailing)
                                Text(verbatim: coach.record).fontWeight(.bold).monospacedDigit().frame(width: 64, alignment: .trailing)
                                Text(verbatim: coach.playoffWins + coach.playoffLosses > 0 ? "\(coach.playoffWins)–\(coach.playoffLosses)" : "–")
                                    .monospacedDigit().frame(width: 48, alignment: .trailing)
                                Text(verbatim: coach.titles > 0 ? String(coach.titles) : "–").fontWeight(.bold).monospacedDigit()
                                    .foregroundStyle(coach.titles > 0 ? Palette.goldInk : Color.secondary)
                                    .frame(width: 36, alignment: .trailing)
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: "\(coach.name), \(coach.summary)"))
                        }
                    } header: {
                        HStack(spacing: 4) {
                            Text("Head coaches")
                            Spacer(minLength: 4)
                            AlmanacLabel(text: "Yrs").frame(width: 30, alignment: .trailing)
                            AlmanacLabel(text: "W-L").frame(width: 64, alignment: .trailing)
                            AlmanacLabel(text: "Playoff").frame(width: 48, alignment: .trailing)
                            AlmanacLabel(text: "Titles").frame(width: 36, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .task(id: seasonRequest) {
            guard let seasonRequest else { return }
            if seasonResults?.0 != seasonRequest {
                guard let records = await LeagueHistoryReader.shared.seasonAndCareerRecords(in: game, club: scope),
                      !Task.isCancelled else { return }
                seasonResults = (seasonRequest, records)
            }
            guard summaryResults?.0 != seasonRequest,
                  let summary = await LeagueHistoryReader.shared.recordSummary(in: game, club: scope),
                  !Task.isCancelled else { return }
            summaryResults = (seasonRequest, summary)
        }
        .task(id: gameRequest) {
            guard let gameRequest, gameResults?.0 != gameRequest,
                  let records = await LeagueHistoryReader.shared.categorizedGameRecords(in: game, club: scope),
                  !Task.isCancelled else { return }
            gameResults = (gameRequest, records)
        }
        .task(id: request) {
            guard active?.0 != request,
                  let people = await LeagueHistoryReader.shared.activePlayers(in: game),
                  !Task.isCancelled else { return }
            active = (request, people)
        }
        .modifier(AlmanacTitle(title: embedded ? nil : (club.map { "\(clubName(game, $0)) records" } ?? "Record book")))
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
        }.navigationTitle("Club histories").playerFiles()
    }
}

/// A club's history as tables: wins by season as bars, each season's record and finish, career leaders and honors.
struct ClubHistoryRoom: View {
    private static let categories: [RecordCategory] = [.passYards, .rushYards, .receivingYards, .sacks, .interceptions]

    let game: Career
    let club: Int
    @State private var loadedLeaders: (RecordRead, [RecordCategory: RecordEntry])?
    @State private var loadedHonorees: (RecordRead, ClubHonorees)?

    var body: some View {
        let request = RecordRead(game, club: club)
        let leaders = loadedLeaders.flatMap { $0.0 == request ? $0.1 : nil }
        let honorees = loadedHonorees.flatMap { $0.0 == request ? $0.1 : nil }
        let titles = game.clubChampionships(club)
        let seasons = game.clubSeasonHistory(club)
        let wins = seasons.reduce(0) { $0 + $1.standing.wins }, losses = seasons.reduce(0) { $0 + $1.standing.losses }
        List {
            Section {
                HStack(spacing: 12) {
                    ClubCrest(club: club).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: game.clubs[club].name).font(.system(.title3, design: .serif).bold())
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(verbatim: titles.isEmpty ? "No championships yet" : "Champions " + titles.map(String.init).joined(separator: ", "))
                            .font(.caption).foregroundStyle(titles.isEmpty ? Color.secondary : Palette.goldInk)
                    }
                }
                .accessibilityElement(children: .combine)
                HStack(spacing: 6) {
                    AlmanacTile(label: "Record", value: "\(wins)–\(losses)")
                    AlmanacTile(label: "Playoffs", value: String(seasons.filter { $0.seed != nil }.count))
                    AlmanacTile(label: "Titles", value: String(titles.count), tint: titles.isEmpty ? Color.primary : Palette.goldInk)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                if seasons.count > 1 { ClubWinsChart(seasons: Array(seasons.prefix(16).reversed()), titles: Set(titles)) }
                NavigationLink("Club record book") { RecordBookRoom(game: game, club: club) }
            }
            Section {
                ForEach(seasons) { season in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: String(season.year)).fontWeight(.bold).monospacedDigit().frame(width: 44, alignment: .leading)
                        Text(verbatim: season.standing.label).monospacedDigit().frame(width: 50, alignment: .leading)
                        Text(verbatim: almanacOrdinal(season.divisionFinish)).foregroundStyle(Color.secondary).frame(width: 34, alignment: .leading)
                        Text(verbatim: season.seed.map(String.init) ?? "–").monospacedDigit().foregroundStyle(Color.secondary)
                            .frame(width: 26, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: season.result)
                                .foregroundStyle(titles.contains(season.year) ? Palette.goldInk : (season.seed == nil ? Color.secondary : Color.primary))
                            if let coach = season.coach {
                                Text(verbatim: coach).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                HStack(spacing: 6) {
                    AlmanacLabel(text: "Year").frame(width: 44, alignment: .leading)
                    AlmanacLabel(text: "W-L").frame(width: 50, alignment: .leading)
                    AlmanacLabel(text: "Div").frame(width: 34, alignment: .leading)
                    AlmanacLabel(text: "Seed").frame(width: 26, alignment: .leading)
                    AlmanacLabel(text: "Finish and coach")
                    Spacer(minLength: 0)
                }
            }
            Section("Career leaders") {
                if let leaders {
                    ForEach(Self.categories) { category in
                        if let leader = leaders[category] {
                            HonoreeLink(game: game, player: leader.player) {
                                AlmanacPlayerRow(game: game, player: leader.player, club: club, name: leader.name,
                                                 detail: category.rawValue) {
                                    Text(verbatim: category.format(leader.value)).font(.system(.subheadline, design: .serif).bold())
                                        .monospacedDigit().foregroundStyle(Color.primary)
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(verbatim: "\(category.rawValue), \(leader.name), \(category.format(leader.value))"))
                            }
                            .accessibilityIdentifier("club-career-leader-\(category.rawValue)")
                        }
                    }
                } else {
                    ProgressView("Loading career leaders…")
                }
            }
            if honorees == nil {
                Section { ProgressView("Loading club honors…") }
            }
            if let winners = honorees?.winners, !winners.isEmpty {
                Section("Award winners") {
                    ForEach(winners) { winner in
                        HonoreeLink(game: game, player: winner.player) {
                            AlmanacPlayerRow(game: game, player: winner.player, club: club, lead: String(winner.year),
                                             name: winner.name, detail: winner.award) { EmptyView() }
                        }
                    }
                }
            }
            if let members = honorees?.members, !members.isEmpty {
                Section("Hall of Famers") {
                    ForEach(members) { member in
                        HonoreeLink(game: game, player: member.player) {
                            AlmanacPlayerRow(game: game, player: member.player, club: club, name: member.name,
                                             detail: member.position?.rawValue ?? "") {
                                Text(verbatim: game.hallOfFameInduction(for: member.player).map { "Class of \(String($0))" } ?? "")
                                    .font(.caption.weight(.bold)).foregroundStyle(Palette.goldInk)
                            }
                        }
                    }
                }
            }
        }
        .task(id: request) {
            guard loadedLeaders?.0 != request,
                  let leaders = await LeagueHistoryReader.shared.clubCareerLeaders(in: game, categories: Self.categories, club: club),
                  !Task.isCancelled else { return }
            loadedLeaders = (request, leaders)
        }
        .task(id: request) {
            guard loadedHonorees?.0 != request,
                  let honorees = await LeagueHistoryReader.shared.clubHonorees(in: game, club: club),
                  !Task.isCancelled else { return }
            loadedHonorees = (request, honorees)
        }
        .navigationTitle("\(game.clubs[club].name) history").playerFiles()
    }
}

/// Wins by season as bars, oldest first: gold for a title, the accent for a playoff season, grey otherwise.
private struct ClubWinsChart: View {
    let seasons: [ClubSeasonHistory]
    let titles: Set<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(seasons) { season in
                    VStack(spacing: 2) {
                        Text(verbatim: String(season.standing.wins)).font(.system(size: 10, weight: .bold)).monospacedDigit()
                        RoundedRectangle(cornerRadius: 2)
                            .fill(titles.contains(season.year) ? Palette.goldInk
                                  : (season.seed != nil ? Color("PitchAccent") : Color(uiColor: .systemGray3)))
                            .frame(height: CGFloat(season.standing.wins) * 4 + 2)
                        Text(verbatim: "'" + String(String(season.year).suffix(2))).font(.system(size: 9)).monospacedDigit()
                            .foregroundStyle(Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text("Gold: title. Green: playoffs. Grey: missed.").font(.caption2).foregroundStyle(Color.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Wins by season: " + seasons.map { "\(String($0.year)) \($0.standing.wins)" }.joined(separator: ", ")))
    }
}
