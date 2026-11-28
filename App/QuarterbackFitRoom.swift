import SwiftUI

struct QuarterbackFitRoom: View {
    let career: Career
    let club: Int
    let prospect: Prospect
    @State private var environment: PassingEnvironment?
    @State private var comparison: Int?
    @State private var first: PassingProjection?
    @State private var second: PassingProjection?

    private var candidates: [Prospect] {
        (career.draft?.board ?? []).filter { $0.id != prospect.id && $0.athlete.position == .qb && $0.teamID == nil }
            .sorted { ($0.publicRank ?? .max) < ($1.publicRank ?? .max) }
    }

    var body: some View {
        List {
            if let room = environment {
                Section("Our offense") {
                    ForEach(room.notes, id: \.self) { Text($0) }
                }
                if let first {
                    Section("Compare with") {
                        Picker("Quarterback", selection: $comparison) {
                            Text(room.starterName.map { "\($0) · QB1" } ?? "Open QB job").tag(nil as Int?)
                            ForEach(candidates) { Text($0.athlete.name).tag(Optional($0.id)) }
                        }.accessibilityIdentifier("passing-comparator")
                    }
                    Section("Same practice calls") {
                        ForEach(PassingProjection.measures.indices, id: \.self) { i in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(PassingProjection.measures[i]).font(.headline)
                                LabeledContent(first.name, value: first.readings[i])
                                if let second { LabeledContent(second.name, value: second.readings[i]) }
                            }.monospacedDigit()
                        }
                        if let second { Text(first.comparison(with: second)) }
                    }
                    Section("Scout's assumptions") {
                        Text("\(first.name) · \(first.scouting)")
                        if let second { Text("\(second.name) · \(second.scouting)") }
                        Text(PassingEnvironment.method).font(.footnote)
                    }
                }
            } else { ProgressView("Preparing division practice calls…") }
        }
        .navigationTitle(prospect.athlete.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard environment == nil else { return }
            let room = career.passingEnvironment(for: club)
            first = room.projection(for: prospect)
            second = room.startingProjection()
            environment = room
        }
        .onChange(of: comparison) { _, id in
            guard let room = environment else { return }
            second = candidates.first { $0.id == id }.flatMap { room.projection(for: $0) } ?? room.startingProjection()
        }
    }
}
