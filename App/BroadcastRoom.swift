import SwiftUI

struct BroadcastRoom: View {
    let game: GameRecord
    let career: Career
    @Environment(\.dismiss) private var dismiss
    @State private var cursor = 0
    @State private var report = Report.plays
    @State private var box: BoxScoreSelection

    private enum Report: String, CaseIterable {
        case plays = "Play by play", box = "Box score"
    }

    init(game: GameRecord, career: Career) {
        self.game = game
        self.career = career
        _box = State(initialValue: BoxScoreSelection(game: game, career: career))
    }

    private var visible: ArraySlice<PlayEvent> { game.events.prefix(cursor) }

    private func points(_ club: Int) -> Int {
        visible.reduce(0) { $0 + $1.points(for: club) }
    }

    var body: some View {
        let name = career.filmNameLookup()
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(cursor == game.events.count ? "FINAL" : "GAME DAY")
                            .font(.caption.monospaced().bold()).foregroundStyle(Ink.lime)
                        LabeledContent(career.clubs[game.awayID].name, value: String(points(game.awayID)))
                            .accessibilityIdentifier("broadcast-away-score")
                        LabeledContent(career.clubs[game.homeID].name, value: String(points(game.homeID)))
                            .accessibilityIdentifier("broadcast-home-score")
                    }.font(.system(.title2, design: .serif).bold()).foregroundStyle(.white).padding(.vertical, 8)
                }.listRowBackground(Ink.green)
                if cursor < game.events.count {
                    let next = game.events[cursor]
                    Section("On the field") {
                        Text(career.clubs[next.onside?.kickingClub ?? next.offenseID].name).font(.headline)
                        let situation = next.kind == .kickoff ? (next.onside == nil ? "Receiving the kickoff" : "Declared onside kick") : next.downAndSpot
                        Text("\(next.filmClock) · \(situation)")
                        Button("Next snap") { cursor += 1 }
                        Button("End of drive") {
                            cursor = game.events[cursor...].firstIndex { $0.offenseID != next.offenseID } ?? game.events.count
                        }
                        Button("Next highlight") {
                            let index = game.events[cursor...].firstIndex { $0.points > 0 || $0.yards >= 20 || $0.onside != nil || [.fumble,.interception].contains($0.kind) }
                            cursor = index.map { $0 + 1 } ?? game.events.count
                        }
                        Button("Final whistle") { cursor = game.events.count }
                    }
                }
                if !visible.isEmpty {
                    Section {
                        Picker("Game report", selection: $report) {
                            ForEach(Report.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented).accessibilityIdentifier("broadcast-report")
                    }
                }
                if !visible.isEmpty && report == .box {
                    // The scoring summary names the winner, so it waits for the final whistle.
                    if cursor == game.events.count { ScoringSummaryLink(career: career, game: game) }
                    BoxScoreRows(game: game.through(cursor), career: career, selection: $box)
                } else if !visible.isEmpty {
                    Section {
                        ForEach(visible.suffix(15).reversed()) { event in
                            FilmRow(play: event, club: career.clubs[event.filmClubID].name, film: event.film(name: name, clubName: { career.clubs[$0].name }))
                        }
                    }
                }
            }
            .navigationTitle("Broadcast")
            .toolbar { Button("Close") { dismiss() } }
        }
    }
}
