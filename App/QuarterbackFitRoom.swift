import SwiftUI

struct QuarterbackFitRoom: View {
    let career: Career
    let club: Int
    let prospect: Prospect
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var valueWidth: CGFloat = 73
    @State private var environment: PassingEnvironment?
    @State private var comparison: Int?
    @State private var first: PassingProjection?
    @State private var second: PassingProjection?

    private let tableLabels = ["Net yards / play", "Scouting range", "Downfield throws", "Sacks",
                               "Interceptions", "Scrambles · yards per run", "First pressure · inside / edge", "Second read · throws / pressures"]

    private var candidates: [Prospect] {
        (career.draft?.board ?? []).filter { $0.id != prospect.id && $0.athlete.position == .qb && $0.teamID == nil }
            .sorted { ($0.publicRank ?? .max) < ($1.publicRank ?? .max) }
    }

    var body: some View {
        List {
            if let room = environment {
                if let first {
                    Section("Quarterbacks") {
                        HStack {
                            PlayerHeadshot(athlete: prospect.athlete, career: career, affiliation: prospect.school)
                            VStack(alignment: .leading) {
                                MarketLineText(line: career.draftMarketLine(for: prospect, observer: club))
                                Text(prospect.school).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        HStack {
                            if let rival = candidates.first(where: { $0.id == comparison }) {
                                PlayerHeadshot(athlete: rival.athlete, career: career, affiliation: rival.school)
                            } else if let starter = career.clubs[club].depth(at: .qb).first(where: { $0.weeksOut == 0 }) {
                                PlayerHeadshot(athlete: starter, career: career, affiliation: career.clubs[club].name)
                            }
                            Picker("Compare with", selection: $comparison) {
                                Text(room.starterName.map { "\($0) · QB1" } ?? "Open QB job").tag(nil as Int?)
                                ForEach(candidates) { Text(career.draftMarketLine(for: $0, observer: club).text).tag(Optional($0.id)) }
                            }.accessibilityIdentifier("passing-comparator")
                        }
                    }
                    Section("Same practice calls") {
                        if typeSize.isAccessibilitySize {
                            ForEach(PassingProjection.measures.indices, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(PassingProjection.measures[i]).font(.headline)
                                    LabeledContent(first.name, value: first.readings[i])
                                    if let second { LabeledContent(second.name, value: second.readings[i]) }
                                }.monospacedDigit()
                            }
                        } else {
                            HStack(alignment: .bottom, spacing: 8) {
                                Text("Measure").frame(maxWidth: .infinity, alignment: .leading)
                                Text(first.name).frame(width: valueWidth, alignment: .trailing)
                                if let second { Text(second.name).frame(width: valueWidth, alignment: .trailing) }
                            }.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(PassingProjection.measures.indices, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 4) {
                                    if i == 2 { Text("Per 100 dropbacks").font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(tableLabels[i]).frame(maxWidth: .infinity, alignment: .leading)
                                        Text(first.readings[i]).frame(width: valueWidth, alignment: .trailing)
                                        if let second { Text(second.readings[i]).frame(width: valueWidth, alignment: .trailing) }
                                    }
                                }
                                .font(.subheadline).monospacedDigit()
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(PassingProjection.measures[i])
                                .accessibilityValue([first.name + " " + first.readings[i], second.map { $0.name + " " + $0.readings[i] }].compactMap { $0 }.joined(separator: ", "))
                                .accessibilityIdentifier("passing-measure-\(i)")
                                .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                            }
                        }
                        if let second { Text(first.comparison(with: second)) }
                    }
                    .environment(\.defaultMinListRowHeight, typeSize.isAccessibilitySize ? 44 : 30)
                    DisclosureGroup("Practice personnel and calls") {
                        ForEach(room.notes, id: \.self) { Text($0) }
                    }
                    DisclosureGroup("Scout's assumptions") {
                        Text("\(first.name) · \(first.scouting)")
                        if let second { Text("\(second.name) · \(second.scouting)") }
                        Text(PassingEnvironment.method).font(.footnote)
                    }
                } else {
                    Section("Our offense") { ForEach(room.notes, id: \.self) { Text($0) } }
                }
            } else { ProgressView("Preparing division practice calls…") }
        }
        .navigationTitle(prospect.athlete.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard environment == nil else { return }
            let room = career.passingEnvironment(for: club)
            first = room.projection(for: prospect, scoutedOverall: career.draftScoutingEstimate(of: prospect, observer: club))
            second = room.startingProjection()
            environment = room
        }
        .onChange(of: comparison) { _, id in
            guard let room = environment else { return }
            second = candidates.first { $0.id == id }.flatMap { file in
                room.projection(for: file, scoutedOverall: career.draftScoutingEstimate(of: file, observer: club))
            } ?? room.startingProjection()
        }
    }
}
