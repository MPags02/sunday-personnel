import SwiftUI

struct ArchivedGameRoom: View {
    let game: Career
    let entry: FilmEntry
    var body: some View {
        List {
            Section {
                ClubScoreLine(club: game.clubs[entry.away], points: entry.awayPoints, away: true)
                ClubScoreLine(club: game.clubs[entry.home], points: entry.homePoints, away: false)
            } header: { Text("\(String(entry.year)) · \(Career.weekName(entry.week))") }
            ForEach(entry.plays) { play in
                Section {
                    if let note = entry.reviewNote, entry.reviewPlayID == play.id { Text(note).font(.headline) }
                    Text(play.detail)
                    if let attack = play.attack, let coverage = play.coverage {
                        Text("\(attack.rawValue) against \(coverage.rawValue)").font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("\(entry.reviewPlayID == play.id ? "Staff film · " : "")Q\(play.quarter) · \(play.seconds / 60):\(String(format: "%02d", play.seconds % 60))")
                }
            }
        }.navigationTitle("Key plays")
    }
}
