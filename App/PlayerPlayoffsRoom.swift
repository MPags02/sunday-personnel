import SwiftUI

struct PlayerPlayoffsRoom: View {
    let game: Career
    let athlete: Athlete
    @State private var season: Int?

    var body: some View {
        let record = game.playoffRecord(for: athlete.id, season: season)
        List {
            Picker("Period", selection: $season) {
                Text("Career playoffs").tag(Optional<Int>.none)
                ForEach(game.playedPlayoffYears, id: \.self) { year in
                    Text(String(year)).tag(Optional(year))
                }
            }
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
            if !record.games.isEmpty {
                Section("Games") {
                    ForEach(record.games) { row in
                        NavigationLink {
                            List {
                                Text("\(String(row.year)) · \(game.weekName(for: row.week))")
                                Text(game.clubs[row.club].name)
                                Text(row.result(in: game))
                                let position = row.player.position ?? athlete.position
                                Text(row.player.line.headline(at: position)).bold()
                                ForEach(Array(row.player.line.supportingFacts(at: position).enumerated()), id: \.offset) { _, fact in Text(fact) }
                            }.navigationTitle(athlete.name).navigationBarTitleDisplayMode(.inline)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(String(row.year)) · \(game.weekName(for: row.week))").font(.caption).foregroundStyle(.secondary)
                                Text(row.result(in: game))
                                Text(row.player.line.headline(at: row.player.position ?? athlete.position)).font(.subheadline).bold()
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Playoff statistics").navigationBarTitleDisplayMode(.inline)
    }
}
