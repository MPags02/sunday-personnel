import SwiftUI

struct LeagueLeaders: View {
    let game: Career
    @State private var stat: LeaderStat = .passing
    @State private var season: Int?
    @State private var query = ""

    init(game: Career, startingYear: Int? = nil) {
        self.game = game
        _season = State(initialValue: startingYear ?? game.year)
    }

    var body: some View {
        List {
            Picker("Season", selection: $season) {
                Text("Career totals").tag(Optional<Int>.none)
                ForEach(Array(Set(game.history.map(\.year) + [game.year])).sorted(by: >), id: \.self) { year in
                    Text(String(year)).tag(Optional(year))
                }
            }
            Picker("Statistic", selection: $stat) {
                ForEach(LeaderStat.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            let rows = game.leagueLeaders(in: season, for: stat)
            let matching = query.isEmpty ? rows : rows.filter { $0.name.localizedCaseInsensitiveContains(query) }
            Section("Regular season") {
                if rows.isEmpty { Text("No qualifying plays yet.").foregroundStyle(.secondary) }
                else if matching.isEmpty { ContentUnavailableView.search(text: query) }
                ForEach(matching) { row in
                    NavigationLink {
                        List {
                            LabeledContent(stat.label, value: row.total.formatted())
                                .accessibilityIdentifier("league-leader-total")
                            if let athlete = row.athlete {
                                NavigationLink("Player file") {
                                    AthleteCard(athlete: athlete, line: game.statistics[row.id])
                                }
                            }
                            Section("By season and club") {
                                ForEach(Array(row.contributions.enumerated()), id: \.offset) { _, part in
                                    let name = part.club.flatMap { game.clubs.indices.contains($0) ? game.clubs[$0].name : nil }
                                    LabeledContent {
                                        Text(part.total.formatted())
                                    } label: {
                                        Text(name ?? "Club unrecorded")
                                        Text(String(part.year))
                                    }
                                }
                            }
                        }.navigationTitle(row.name).navigationBarTitleDisplayMode(.inline)
                    } label: {
                        LabeledContent("\(row.rank). \(row.name)", value: row.total.formatted())
                    }.accessibilityIdentifier("league-leader-\(row.id)")
                }
            }
        }
        .navigationTitle("League leaders")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find a leader")
    }
}
