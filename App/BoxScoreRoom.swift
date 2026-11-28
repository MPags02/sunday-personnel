import SwiftUI

struct BoxScoreRoom: View {
    let game: GameRecord
    let career: Career
    @State private var away = true

    var body: some View {
        let club = away ? game.awayID : game.homeID
        List {
            Picker("Club", selection: $away) {
                Text(career.clubs[game.awayID].name).tag(true)
                Text(career.clubs[game.homeID].name).tag(false)
            }
            Section("Team totals") {
                ForEach(BoxStat.allCases, id: \.self) { stat in
                    let contributing = game.events.filter { stat.contribution($0, for: club) != nil }
                    let total = contributing.reduce(0) { $0 + (stat.contribution($1, for: club) ?? 0) }
                    NavigationLink {
                        List(contributing) { play in FilmRow(play: play, career: career) }
                            .navigationTitle(stat.rawValue)
                    } label: {
                        LabeledContent(stat.rawValue, value: String(total))
                    }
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
        let snaps: Int
    }

    private func participants(for club: Int) -> [PlayerRow] {
        var ids = Set<Int>()
        for play in game.events { ids.formUnion(play.offenseID == club ? play.offensiveUnit : play.defensiveUnit) }
        let people = career.currentPersonnel()
        return ids.compactMap { id in
            guard let line = game.players[id] else { return nil }
            var parts: [String] = []
            if line.attempts > 0 { parts.append("\(line.completions)/\(line.attempts) passing · \(line.passYards) yd") }
            if line.rushes > 0 { parts.append("\(line.rushes) carries · \(line.rushYards) yd") }
            if line.targets > 0 { parts.append("\(line.catches)/\(line.targets) receiving · \(line.receivingYards) yd") }
            if line.pressures > 0 { parts.append("\(line.pressures) pressures · \(line.defensiveSacks) sacks") }
            if line.fieldGoalAttempts > 0 { parts.append("\(line.fieldGoals)/\(line.fieldGoalAttempts) FG") }
            if line.takeaways > 0 { parts.append("\(line.takeaways) takeaways") }
            if let yards = line.returnYards { parts.append("\(yards) return yards") }
            if parts.isEmpty { parts = ["\(line.snaps) snaps"] }
            let name = people[id]?.player.name ?? career.priorSeasons(id).last?.name ?? "Player \(id)"
            return PlayerRow(id: id, name: name, summary: parts.joined(separator: " · "), snaps: line.snaps)
        }.sorted { $0.snaps == $1.snaps ? $0.id < $1.id : $0.snaps > $1.snaps }
    }
}

struct FilmRow: View {
    let play: PlayEvent
    let career: Career
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Q\(play.quarter)  \(play.seconds / 60):\(String(format: "%02d", play.seconds % 60))   ·   \(career.clubs[play.offenseID].name)")
                .font(.caption.monospaced()).foregroundStyle(.secondary)
            Text(play.detail)
            if let attack = play.attack, let coverage = play.coverage {
                Text("\(attack.rawValue) vs \(coverage.rawValue) · \(play.extraBlocker == true ? "Back in protection" : "Back available")")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if play.kind != .kickoff {
                Text("\(play.down) & \(play.toGo)  ·  \(play.yards) yd").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 3).accessibilityElement(children: .combine)
    }
}
