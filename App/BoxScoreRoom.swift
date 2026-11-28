import SwiftUI

struct BoxScoreRoom: View {
    let game: GameRecord
    let career: Career
    @State private var away = true

    var body: some View {
        let club = away ? game.awayID : game.homeID
        let attemptedOnside = game.events.contains { $0.onside?.kickingClub == club }
        List {
            Picker("Club", selection: $away) {
                Text(career.clubs[game.awayID].name).tag(true)
                Text(career.clubs[game.homeID].name).tag(false)
            }
            Section("Team totals") {
                ForEach(BoxStat.allCases.filter { $0 != .onside || attemptedOnside }, id: \.self) { stat in
                    let contributing = game.events.filter { stat.contribution($0, for: club) != nil }
                    let total = contributing.reduce(0) { $0 + (stat.contribution($1, for: club) ?? 0) }
                    NavigationLink {
                        List {
                            Section {
                                ForEach(contributing) { play in FilmRow(play: play, career: career) }
                            } header: {
                                Text(stat.rawValue).font(.title2.bold()).foregroundStyle(.primary)
                                    .textCase(nil).fixedSize(horizontal: false, vertical: true)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }.navigationTitle(career.clubs[club].name).navigationBarTitleDisplayMode(.inline)
                    } label: {
                        LabeledContent(stat.rawValue, value: String(total))
                    }
                    .accessibilityIdentifier("box-stat-\(stat.rawValue)")
                    .disabled(contributing.isEmpty)
                }
            }
            Section("Player lines") {
                ForEach(participants(for: club), id: \.id) { row in
                    NavigationLink {
                        GameRoom(game: game, career: career, playerID: row.id)
                    } label: {
                        HStack {
                            PlayerPortraitView(portrait: PlayerPortrait(career: career.id, player: row.id,
                                affiliation: career.clubs[club].name, away: away)).frame(width: 32, height: 36)
                            VStack(alignment: .leading) {
                                Text(row.name).font(.headline)
                                Text(row.summary).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Box score")
    }

    private struct PlayerRow {
        let id: Int
        let name, summary: String
    }

    private func participants(for club: Int) -> [PlayerRow] {
        let people = career.currentPersonnel()
        return game.participants(for: club).compactMap { id in
            guard let line = game.players[id] else { return nil }
            let name = people[id]?.player.name ?? career.priorSeasons(id).last?.name ?? "Player \(id)"
            return PlayerRow(id: id, name: name, summary: line.boxSummary)
        }
    }
}

struct FilmRow: View {
    let play: PlayEvent
    let career: Career
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Q\(play.quarter)  \(play.seconds / 60):\(String(format: "%02d", play.seconds % 60))   ·   \(career.clubs[play.filmClubID].name)")
                .font(.caption.monospaced()).foregroundStyle(.secondary)
            Text(play.detail)
            if let scheme = play.schemeSummary {
                Text(scheme)
                    .font(.caption).foregroundStyle(.secondary)
            }
            if play.kind != .kickoff {
                Text("\(play.down) & \(play.toGo)  ·  \(play.yards) yd").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 3).accessibilityElement(children: .combine)
    }
}
