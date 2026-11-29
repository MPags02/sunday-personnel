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

    init(career: Career, archive: FilmEntry) {
        self.career = career; summary = archive.recordedScoringSummary; clips = archive.plays
        away = archive.away; home = archive.home; awayScore = archive.awayPoints; homeScore = archive.homePoints
    }

    var body: some View {
        if let summary {
            NavigationLink("Scoring plays") {
                let name = career.filmNameLookup()
                List {
                    Section(summary.finalLabel) {
                        ClubScoreLine(club: career.clubs[away], points: awayScore, away: true)
                        ClubScoreLine(club: career.clubs[home], points: homeScore, away: false)
                    }
                    if summary.plays.isEmpty { Text("No scoring plays") }
                    ForEach(summary.plays.reversed()) { row in
                        let clip = clips.first { $0.id == row.id }
                        if let clip {
                            NavigationLink {
                                List {
                                    scoringRow(row, name: name)
                                    FilmRow(play: clip, club: career.clubs[clip.filmClubID].name, film: clip.film(name: name, clubName: { career.clubs[$0].name }))
                                }.navigationTitle("Scoring play")
                            } label: { scoringRow(row, name: name) }
                        } else { scoringRow(row, name: name) }
                    }
                }.navigationTitle("Scoring plays").navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func scoringRow(_ row: ScoringPlay, name: (Int) -> String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(row.clock) · \(career.clubs[row.clubID].name)").font(.caption).foregroundStyle(.secondary)
            Text(row.description(name: name)).font(.headline)
            Text("\(row.change(home: home)) · \(row.scoreChange(home: home)) away–home").font(.subheadline).monospacedDigit()
            if let conversion = row.conversion { Text(conversion).font(.caption).foregroundStyle(.secondary) }
        }
    }
}
