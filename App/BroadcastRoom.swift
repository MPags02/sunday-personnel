import SwiftUI

struct BroadcastRoom: View {
    let game: GameRecord
    let career: Career
    @Environment(\.dismiss) private var dismiss
    @State private var cursor = 0
    @State private var report = Report.plays
    @State private var box: BoxScoreSelection
    @State private var boxScore: BroadcastBoxScore
    @State private var filmNames: ((Int) -> String)?

    private enum Report: String, CaseIterable {
        case plays = "Play by play", box = "Box score"
    }

    init(game: GameRecord, career: Career) {
        self.game = game
        self.career = career
        _box = State(initialValue: BoxScoreSelection(game: game, career: career))
        _boxScore = State(initialValue: BroadcastBoxScore(game: game))
    }

    private var visible: ArraySlice<PlayEvent> { game.events.prefix(cursor) }

    private func points(_ club: Int) -> Int {
        visible.reduce(0) { $0 + $1.points(for: club) }
    }

    private var reportSelection: Binding<Report> {
        Binding(get: { report }, set: { next in
            if next == .box { boxScore.reveal(through: cursor) }
            report = next
        })
    }

    private func advance(to count: Int) {
        if filmNames == nil { filmNames = career.filmNameLookup() }
        if report == .box { boxScore.reveal(through: count) }
        cursor = count
    }

    var body: some View {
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
                        Button("Next snap") { advance(to: cursor + 1) }
                        Button("End of drive") {
                            let end = game.events[cursor...].firstIndex { $0.offenseID != next.offenseID } ?? game.events.count
                            advance(to: end)
                        }
                        Button("Next highlight") {
                            let index = game.events[cursor...].firstIndex { $0.isHighlight }
                            advance(to: index.map { $0 + 1 } ?? game.events.count)
                        }
                        Button("Final whistle") { advance(to: game.events.count) }
                    }
                }
                if !visible.isEmpty {
                    Section {
                        Picker("Game report", selection: reportSelection) {
                            ForEach(Report.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented).accessibilityIdentifier("broadcast-report")
                    }
                }
                if !visible.isEmpty && report == .box {
                    // The scoring summary names the winner, so it waits for the final whistle.
                    if cursor == game.events.count { ScoringSummaryLink(career: career, game: game) }
                    BoxScoreRows(game: boxScore.record, career: career, selection: $box)
                } else if !visible.isEmpty, let name = filmNames {
                    Section {
                        ForEach(visible.suffix(15).reversed()) { event in
                            FilmRow(play: event, club: career.clubs[event.filmClubID].name, film: event.film(name: name, clubName: { career.clubs[$0].name }))
                        }
                    }
                }
            }
            .navigationTitle("Broadcast").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close") { dismiss() } }
        }
    }
}
