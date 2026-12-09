import SwiftUI

private actor QuarterbackPracticeReader {
    static let shared = QuarterbackPracticeReader()

    struct Practice {
        let environment: PassingEnvironment
        let first, starter: PassingProjection?
        let candidates: [Prospect]
    }

    func prepare(in career: Career, club: Int, prospect: Prospect) -> Practice? {
        guard !Task.isCancelled else { return nil }
        let environment = career.passingEnvironment(for: club)
        guard !Task.isCancelled else { return nil }
        let first = project(prospect, in: environment, career: career, club: club)
        guard !Task.isCancelled else { return nil }
        let starter = environment.startingProjection()
        let candidates = (career.draft?.board ?? []).filter {
            $0.id != prospect.id && $0.athlete.position == .qb && $0.teamID == nil
        }.sorted { ($0.publicRank ?? .max) < ($1.publicRank ?? .max) }
        guard !Task.isCancelled else { return nil }
        return Practice(environment: environment, first: first, starter: starter, candidates: candidates)
    }

    func project(_ prospect: Prospect, in environment: PassingEnvironment, career: Career, club: Int) -> PassingProjection? {
        guard !Task.isCancelled else { return nil }
        let estimate = career.prospectEstimate(for: prospect, observer: club)
        let projection = environment.projection(for: prospect, scoutedOverall: estimate)
        return Task.isCancelled ? nil : projection
    }
}

struct QuarterbackFitRoom: View {
    let career: Career
    let club: Int
    let prospect: Prospect
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var valueWidth: CGFloat = 73
    @State private var practice: QuarterbackPracticeReader.Practice?
    @State private var comparison: Int?
    @State private var projections: [Int: PassingProjection] = [:]

    private let tableLabels = ["Net yards / play", "Scouting range", "Downfield throws", "Sacks",
                               "Interceptions", "Scrambles · yards per run", "First pressure · inside / edge", "Second read · throws / pressures"]

    var body: some View {
        List {
            if let practice {
                let room = practice.environment
                let candidates = practice.candidates
                let second = comparison == nil ? practice.starter : comparison.flatMap { projections[$0] }
                if let first = practice.first {
                    Section("Quarterbacks") {
                        HStack {
                            PlayerHeadshot(athlete: prospect.athlete, career: career, affiliation: prospect.school)
                            VStack(alignment: .leading) {
                                MarketLineText(line: career.marketLine(for: prospect, observer: club))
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
                                ForEach(candidates) { Text(career.marketLine(for: $0, observer: club).text).tag(Optional($0.id)) }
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
                        if let second {
                            Text(first.comparison(with: second))
                        } else if comparison != nil {
                            ProgressView("Comparing practice calls…")
                        }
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
        .navigationTitle(prospect.athlete.name).playerFiles()
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard practice == nil,
                  let prepared = await QuarterbackPracticeReader.shared.prepare(in: career, club: club, prospect: prospect),
                  !Task.isCancelled else { return }
            practice = prepared
        }
        .task(id: comparison) {
            guard let id = comparison, projections[id] == nil, let practice,
                  let file = practice.candidates.first(where: { $0.id == id }),
                  let projection = await QuarterbackPracticeReader.shared.project(
                      file, in: practice.environment, career: career, club: club),
                  !Task.isCancelled, comparison == id else { return }
            projections[id] = projection
        }
    }
}
