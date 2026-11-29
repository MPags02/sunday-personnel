import SwiftUI

struct BoxScoreRoom: View {
    let game: GameRecord
    let career: Career
    @State private var away = true
    @State private var section: Report = .team
    @State private var position: Position?

    private enum Report: String, CaseIterable {
        case team = "Team", players = "Players", charting = "Charting"
    }

    var body: some View {
        let club = away ? game.awayID : game.homeID
        List {
            Picker("Club", selection: $away) {
                Text(career.clubs[game.awayID].name).tag(true)
                Text(career.clubs[game.homeID].name).tag(false)
            }
            Picker("Box score", selection: $section) {
                ForEach(Report.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)

            if section == .players {
                let rows = participants(for: club)
                Picker("Position", selection: $position) {
                    Text("All positions").tag(Optional<Position>.none)
                    ForEach(Position.allCases.filter { pos in rows.contains { $0.position == pos } }) {
                        Text($0.rawValue).tag(Optional($0))
                    }
                }
                ForEach(rows.filter { position == nil || $0.position == position }, id: \.id) { row in
                    NavigationLink {
                        GameRoom(game: game, career: career, playerID: row.id)
                    } label: {
                        HStack {
                            PlayerPortraitView(portrait: PlayerPortrait(career: career.id, player: row.id,
                                affiliation: career.clubs[club].name, away: away)).frame(width: 32, height: 36)
                            VStack(alignment: .leading) {
                                Text([row.position?.rawValue, row.name].compactMap { $0 }.joined(separator: " · ")).font(.headline)
                                Text(row.summary).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }.accessibilityIdentifier("box-player-\(row.id)")
                }
            } else {
                teamRows(club: club)
            }
        }
        .navigationTitle("Box score")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: away) { _, _ in position = nil }
    }

    private func teamRows(club: Int) -> some View {
        let name = career.filmNameLookup()
        let totals: [BoxStat] = [.points, .passing, .rushing, .firstDowns, .sacks, .turnovers, .penalties]
        let stats = section == .team ? totals : BoxStat.allCases.filter { !totals.contains($0) }
        return ForEach(stats, id: \.self) { stat in
            let plays = game.events.filter { stat.contribution($0, for: club) != nil }
            if (stat != .passesDefended || game.chartsPassBreakups == true)
                && (![BoxStat.onside, .progressions].contains(stat) || !plays.isEmpty) {
                let total = plays.reduce(0) { $0 + (stat.contribution($1, for: club) ?? 0) }
                NavigationLink {
                    List {
                        Section {
                            ForEach(plays) { play in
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
                .disabled(plays.isEmpty)
            }
        }
    }

    private struct PlayerRow {
        let id: Int
        let position: Position?
        let name, summary: String
        let dropbacks: Int
    }

    private func participants(for club: Int) -> [PlayerRow] {
        let people = career.currentPersonnel()
        var passers: [PlayerRow] = [], others: [PlayerRow] = []
        for id in game.participants(for: club) {
            guard let line = game.players[id] else { continue }
            let person = people[id]?.player
            let last = person == nil ? career.priorSeasons(id).last : nil
            let row = PlayerRow(id: id, position: person?.position ?? last?.position,
                                name: person?.name ?? last?.name ?? "Player \(id)",
                                summary: line.boxFacts[0], dropbacks: line.attempts + line.sacksTaken)
            if row.position == .qb && row.dropbacks > 0 { passers.append(row) }
            else { others.append(row) }
        }
        return passers.sorted { $0.dropbacks == $1.dropbacks ? $0.id < $1.id : $0.dropbacks > $1.dropbacks } + others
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
