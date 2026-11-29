import SwiftUI

struct BoxScoreRoom: View {
    let game: GameRecord
    let career: Career
    @State private var away = true

    var body: some View {
        let club = away ? game.awayID : game.homeID
        let name = career.filmNameLookup()
        let progressed = game.events.contains { $0.offenseID == club && $0.pass?.secondRead != nil }
        let attemptedOnside = game.events.contains { $0.onside?.kickingClub == club }
        List {
            Picker("Club", selection: $away) {
                Text(career.clubs[game.awayID].name).tag(true)
                Text(career.clubs[game.homeID].name).tag(false)
            }
            Section("Team totals") {
                ForEach(BoxStat.allCases.filter { ($0 != .progressions || progressed) && ($0 != .onside || attemptedOnside) && ($0 != .passesDefended || game.chartsPassBreakups == true) }, id: \.self) { stat in
                    let contributing = game.events.filter { stat.contribution($0, for: club) != nil }
                    let total = contributing.reduce(0) { $0 + (stat.contribution($1, for: club) ?? 0) }
                    NavigationLink {
                        List {
                            Section {
                                ForEach(contributing) { play in
                                    FilmRow(play: play, club: career.clubs[play.filmClubID].name, film: play.film(name: name, focus: stat))
                                }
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
    let club: String
    let film: PlayFilm
    @State private var expanded = false

    var body: some View {
        if film.chart.isEmpty { summary }
        else {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(film.chart) { fact in factRow(fact) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
            } label: { summary }
            .accessibilityIdentifier("snap-\(play.id)")
            .accessibilityHint("Show or hide the snap chart")
        }
    }

    private var summary: some View {
        let situation = play.kind == .kickoff ? play.filmClock : "\(play.filmClock) · \(play.down) & \(play.toGo)"
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(situation) · \(club)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            Text(film.result).font(.headline).foregroundStyle(.primary)
            ForEach(film.credits) { fact in factRow(fact) }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2).accessibilityElement(children: .combine)
            .accessibilityLabel(Text(verbatim: (["\(situation), \(club)", film.result] + film.credits.map(\.line)).joined(separator: ", ")))
    }

    private func factRow(_ fact: FilmFact) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: fact.label + ":").foregroundStyle(.secondary)
            Text(verbatim: fact.value).foregroundStyle(.primary)
        }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: fact.line))
    }
}
