import SwiftUI

struct ArchivedGameRoom: View {
    let game: Career
    let entry: FilmEntry
    var body: some View {
        List {
            Section {
                LabeledContent(game.clubs[entry.away].name, value: String(entry.awayPoints))
                LabeledContent(game.clubs[entry.home].name, value: String(entry.homePoints))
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
