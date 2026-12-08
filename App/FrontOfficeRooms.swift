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
        }.navigationTitle("Trade this pick").playerFiles().navigationBarTitleDisplayMode(.inline)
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
        }.navigationTitle("\(String(year)) playoff results").playerFiles()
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
            // His card while he is on file, his career sheet when only his record is (#500).
            if details != nil {
                NavigationLink("Career player card") { PlayerFileRoom(target: player.map { PlayerFileTarget.athlete($0) } ?? .player(playerID)) }
            }
        }
        .task(id: request) {
            guard loaded?.request != request,
                  let details = await LeagueHistoryReader.shared.awardSeason(in: game, player: playerID, year: year),
                  !Task.isCancelled else { return }
            loaded = (request, details)
        }
        .navigationTitle(name).playerFiles()
    }
}
