import SwiftUI

struct ScoringSummaryLink: View {
    let career: Career
    let summary: GameScoringSummary?
    let away, home, awayScore, homeScore: Int
    let clips: [PlayEvent]

    init(career: Career, game: GameRecord) {
        self.career = career; summary = game.scoringSummary; clips = game.events
        away = game.awayID; home = game.homeID; awayScore = game.awayPoints; homeScore = game.homePoints
    }

    init(career: Career, archive: FilmEntry, playback: ArchivedFilmPlayback) {
        self.career = career
        summary = playback.summary
        clips = playback.clips
        away = archive.away; home = archive.home; awayScore = archive.awayPoints; homeScore = archive.homePoints
    }

    var body: some View {
        if let summary {
            NavigationLink("Scoring plays") {
                let name = career.filmNameLookup()
                ScrollViewReader { reader in
                    List {
                        Section(summary.finalLabel) {
                            ClubScoreLine(club: career.clubs[away], points: awayScore, away: true)
                            ClubScoreLine(club: career.clubs[home], points: homeScore, away: false)
                        }
                        if let decisive = summary.decisivePlay(home: home), decisive.id != summary.plays.last?.id {
                            Button("Deciding score") { reader.scrollTo(decisive.id, anchor: .top) }
                        }
                        if summary.plays.isEmpty { Text("No scoring plays") }
                        ForEach(summary.plays.reversed()) { row in
                            let clip = clips.first { $0.id == row.id }
                            NavigationLink {
                                List {
                                    scoringRow(row, summary: summary, name: name, expanded: true)
                                    if let clip {
                                        FilmRow(play: clip, club: career.clubs[clip.filmClubID].name,
                                                film: clip.film(name: name, clubName: { career.clubs[$0].name }))
                                    }
                                }.navigationTitle("Scoring play").navigationBarTitleDisplayMode(.inline)
                            } label: { scoringRow(row, summary: summary, name: name, expanded: false) }
                            .id(row.id)
                        }
                    }
                }.navigationTitle("Scoring plays").navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func scoringRow(_ row: ScoringPlay, summary: GameScoringSummary, name: (Int) -> String, expanded: Bool) -> some View {
        let deciding = summary.decidingScore(for: row, home: home)
        let headline = row.headline(decision: deciding, name: name)
        let club = deciding == .defensiveTry ? row.defensiveTryReturn?.clubID ?? row.clubID : row.clubID
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(row.clock) · \(career.clubs[club].name)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(row.score).font(.subheadline.bold()).monospacedDigit()
            }
            Text(headline).font(.headline)
            if expanded {
                if let deciding { Text(deciding.rawValue).font(.caption).bold() }
                if headline != row.description(name: name) {
                    Text(row.description(name: name) + " · " + career.clubs[row.clubID].name).font(.caption)
                }
                Text("\(row.change(home: home)) · \(row.scoreChange(home: home)) away–home").font(.subheadline).monospacedDigit()
                if let conversion = row.conversionDetail(name: name, clubName: { career.clubs[$0].name }) { Text(conversion).font(.caption).foregroundStyle(.secondary) }
                if let drive = row.drive { Text(drive.label).font(.caption).foregroundStyle(.secondary) }
            } else if let deciding, row.decidingScorer(deciding, name: name) == nil {
                Text(deciding.rawValue).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
