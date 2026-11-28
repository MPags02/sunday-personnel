import SwiftUI

struct BroadcastRoom: View {
    let game: GameRecord
    let career: Career
    @Environment(\.dismiss) private var dismiss
    @State private var cursor = 0
    private var visible: ArraySlice<PlayEvent> { game.events.prefix(cursor) }

    private func points(_ club: Int) -> Int {
        visible.reduce(0) { $0 + ($1.scoringTeam == club ? $1.points : 0) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(cursor == game.events.count ? "FINAL" : "GAME DAY")
                            .font(.caption.monospaced().bold()).foregroundStyle(Ink.lime)
                        LabeledContent(career.clubs[game.awayID].name, value: String(points(game.awayID)))
                        LabeledContent(career.clubs[game.homeID].name, value: String(points(game.homeID)))
                    }.font(.system(.title2, design: .serif).bold()).foregroundStyle(.white).padding(.vertical, 8)
                }.listRowBackground(Ink.green)
                if cursor < game.events.count {
                    let next = game.events[cursor]
                    Section("On the field") {
                        Text(career.clubs[next.onside?.kickingClub ?? next.offenseID].name).font(.headline)
                        let situation = next.kind == .kickoff ? (next.onside == nil ? "Receiving the kickoff" : "Declared onside kick") : "\(next.down) & \(next.toGo) at the \(next.spot)"
                        Text("Q\(next.quarter) · \(next.seconds / 60):\(String(format: "%02d",next.seconds % 60)) · \(situation)")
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
                    Section("Play by play") {
                        ForEach(visible.suffix(15).reversed()) { event in
                            VStack(alignment: .leading) {
                                Text("Q\(event.quarter) · \(event.seconds / 60):\(String(format: "%02d",event.seconds % 60))")
                                    .font(.caption.monospaced())
                                Text(event.detail)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Broadcast")
            .toolbar { Button("Close") { dismiss() } }
        }
    }
}
