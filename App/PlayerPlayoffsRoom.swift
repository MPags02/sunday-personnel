import SwiftUI

struct PlayerPlayoffsRoom: View {
    let game: Career
    let athlete: Athlete
    @State private var season: Int?
    @State private var loaded: (season: Int?, record: PlayerPlayoffRecord)?

    var body: some View {
        let record = loaded.flatMap { $0.season == season ? $0.record : nil }
        List {
            Picker("Period", selection: $season) {
                Text("Career playoffs").tag(Optional<Int>.none)
                ForEach(game.playedPlayoffYears, id: \.self) { year in
                    Text(String(year)).tag(Optional(year))
                }
            }
            .accessibilityIdentifier("player-playoff-period")
            if let record {
                summary(record)
                if !record.games.isEmpty { games(record) }
            } else {
                ProgressView("Loading playoff statistics…")
            }
        }
        .task(id: season) {
            let selected = season
            if let loaded, loaded.season == selected { return }
            guard let record = await LeagueHistoryReader.shared.playerPlayoffs(in: game, player: athlete.id, season: selected),
                  !Task.isCancelled else { return }
            loaded = (selected, record)
        }
        .navigationTitle("Playoff statistics").navigationBarTitleDisplayMode(.inline)
    }

    private func summary(_ record: PlayerPlayoffRecord) -> some View {
        Section {
            Text(record.appearanceCount)
            if !record.games.isEmpty {
                let position = record.games.first?.player.position ?? athlete.position
                Text(record.total.headline(at: position)).bold()
                let facts = record.total.supportingFacts(at: position)
                if !facts.isEmpty {
                    DisclosureGroup("Playoff totals") {
                        ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in Text(fact) }
                    }
                }
            }
        } footer: {
            if let coverage = record.coverage { Text(coverage) }
        }
    }

    private func games(_ record: PlayerPlayoffRecord) -> some View {
        Section("Games") {
            ForEach(record.games) { row in
                NavigationLink {
                    List {
                        Text("\(String(row.year)) · \(Career.weekName(row.week))")
                        Text(game.clubs[row.club].name)
                        Text(row.result(in: game))
                        let position = row.player.position ?? athlete.position
                        Text(row.player.line.headline(at: position)).bold()
                        ForEach(Array(row.player.line.supportingFacts(at: position).enumerated()), id: \.offset) { _, fact in Text(fact) }
                    }.navigationTitle(athlete.name)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(String(row.year)) · \(Career.weekName(row.week))").font(.caption).foregroundStyle(.secondary)
                        Text(row.result(in: game))
                        Text(row.player.line.headline(at: row.player.position ?? athlete.position)).font(.subheadline).bold()
                    }
                }
                .accessibilityIdentifier("player-playoff-game-\(row.id)")
            }
        }
    }
}

private extension LeagueHistoryReader {
    func playerPlayoffs(in game: Career, player: Int, season: Int?) -> PlayerPlayoffRecord? {
        try? game.playoffRecord(for: player, season: season, checkingCancellation: Task.checkCancellation)
    }
}
