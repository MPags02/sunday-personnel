import SwiftUI

struct ArchivedGameRoom: View {
    let game: Career
    let entry: FilmEntry
    var body: some View {
        let name = game.filmNameLookup()
        List {
            Section {
                ClubScoreLine(club: game.clubs[entry.away], points: entry.awayPoints, away: true)
                ClubScoreLine(club: game.clubs[entry.home], points: entry.homePoints, away: false)
            } header: { Text("\(String(entry.year)) · \(Career.weekName(entry.week))") }
            Section("Key plays") {
                ForEach(entry.plays) { play in
                    let note = entry.reviewPlayID == play.id ? entry.reviewNote : nil
                    FilmRow(play: play, club: game.clubs[play.filmClubID].name, film: play.film(name: name, staffReview: note))
                }
            }
        }.navigationTitle("Key plays")
    }
}
