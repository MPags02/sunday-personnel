import SwiftUI

/// Opens a player's card when he is still on file as a current or retired athlete.
struct HonoreeLink<Label: View>: View {
    let game: Career
    let player: Int
    @ViewBuilder let label: () -> Label

    var body: some View {
        let athlete = game.currentPersonnel()[player]?.player ?? game.retirees?.last { $0.id == player }?.athlete
        if let athlete {
            NavigationLink { AthleteCard(athlete: athlete, line: nil) } label: { label() }
        } else {
            NavigationLink {
                List {
                    ForEach(game.awardHistory(for: player), id: \.self) { Text($0) }
                    ForEach(game.priorSeasons(player).reversed()) { season in
                        Text(game.seasonStatLines(season, at: season.position).joined(separator: "\n"))
                    }
                }.navigationTitle("Career file").navigationBarTitleDisplayMode(.inline)
            } label: { label() }
        }
    }
}

private func clubName(_ game: Career, _ club: Int) -> String {
    game.clubs.indices.contains(club) ? game.clubs[club].name : "Club unrecorded"
}

struct HonorSeasonsRoom: View {
    let game: Career
    var body: some View {
        List {
            Text("Chosen from each season's recorded production. Ratings never enter the vote.")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(game.honorSeasons, id: \.self) { season in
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

    var body: some View {
        List {
            Picker("Team", selection: $team) {
                Text("First team").tag(HonorTeam.firstTeam)
                Text("Second team").tag(HonorTeam.secondTeam)
                Text("Pro Bowl").tag(HonorTeam.proBowl)
            }.pickerStyle(.segmented)
            if let roll = game.honorRoll(year: year) {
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
                            }
                        }
                    }
                }
            }
        }.navigationTitle("\(String(year)) honors").navigationBarTitleDisplayMode(.inline)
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

struct RecordBookRoom: View {
    let game: Career
    var club: Int? = nil
    @State private var span = RecordSpan.season
    @State private var category = RecordCategory.passYards

    var body: some View {
        let records = game.recordBook(category, span: span, club: club)
        List {
            Picker("Span", selection: $span) {
                ForEach(RecordSpan.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Picker("Category", selection: $category) {
                ForEach(RecordCategory.allCases) { Text($0.rawValue).tag($0) }
            }
            Section(span == .game ? "Regular-season games on file" : "Regular seasons on file") {
                if records.isEmpty { Text("No record on file yet.").foregroundStyle(.secondary) }
                ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                    HonoreeLink(game: game, player: record.player) {
                        let when = record.year.map { year in record.week.map { "\(String(year)) · \(game.weekName(for: $0))" } ?? String(year) }
                        VStack(alignment: .leading) {
                            Text("\(index + 1). \(record.name) · \(category.format(record.value))").font(.headline)
                            Text([when, record.club >= 0 ? clubName(game, record.club) : "Several clubs"].compactMap { $0 }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if span != .game {
                Section("Team records") {
                    ForEach(game.teamRecords(club: club)) { record in
                        VStack(alignment: .leading) {
                            Text(record.title).font(.headline)
                            Text("\(clubName(game, record.club)) · \(String(record.year)) · \(record.detail)").font(.subheadline)
                        }
                    }
                }
                let coaches = Array(game.coachRecords(club: club).prefix(10))
                if !coaches.isEmpty {
                    Section("Head coaches") {
                        ForEach(coaches) { coach in
                            VStack(alignment: .leading) {
                                Text(coach.name).font(.headline)
                                Text(coach.summary).font(.subheadline)
                            }
                        }
                    }
                }
            }
        }.navigationTitle(club.map { "\(clubName(game, $0)) records" } ?? "Record book").navigationBarTitleDisplayMode(.inline)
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
        }.navigationTitle("Club histories").navigationBarTitleDisplayMode(.inline)
    }
}

struct ClubHistoryRoom: View {
    let game: Career
    let club: Int
    var body: some View {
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
                ForEach([RecordCategory.passYards, .rushYards, .receivingYards, .sacks, .interceptions]) { category in
                    if let leader = game.recordBook(category, span: .career, club: club, limit: 1).first {
                        HonoreeLink(game: game, player: leader.player) {
                            LabeledContent(category.rawValue, value: "\(leader.name) · \(category.format(leader.value))")
                        }
                    }
                }
            }
        }.navigationTitle("\(game.clubs[club].name) history").navigationBarTitleDisplayMode(.inline)
    }
}

/// Links into honors, the Hall of Fame, record books and club histories for the league history screen.
struct HonorsHistoryLinks: View {
    let game: Career
    var body: some View {
        if !game.honorSeasons.isEmpty {
            NavigationLink("All-Pro and Pro Bowl") { HonorSeasonsRoom(game: game) }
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
