import SwiftUI

private actor ReturnDepthReader {
    struct Row: Identifiable {
        let entry: ReturnDepthCandidate
        let scouting: MarketLine
        var id: Int { entry.id }
    }

    func rows(in career: Career, club: Int) -> [ReturnDuty: [Row]]? {
        do {
            let candidates = try career.returnDepthCandidates(for: club, checkingCancellation: Task.checkCancellation)
            return try candidates.mapValues { entries in
                try entries.map { entry in
                    try Task.checkCancellation()
                    return Row(entry: entry, scouting: career.marketLine(for: entry.player, observer: club))
                }
            }
        } catch { return nil }
    }
}

struct ReturnDepthRoom: View {
    private struct Request: Equatable {
        let career, snapshot: UUID
        let club: Int
    }

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var duty: ReturnDuty = .kickoff
    @State private var query = ""
    @State private var snapshot = UUID()
    @State private var reader = ReturnDepthReader()
    @State private var loaded: (request: Request, rows: [ReturnDuty: [ReturnDepthReader.Row]])?

    var body: some View {
        if let career = store.career {
            let request = Request(career: career.id, snapshot: snapshot, club: club)
            let rows = loaded?.request == request ? loaded?.rows[duty] : nil
            let candidates = rows?.filter {
                query.isEmpty || $0.entry.player.name.localizedCaseInsensitiveContains(query)
                    || $0.entry.depth.localizedCaseInsensitiveContains(query)
            }
            List {
                Section {
                    Picker("Return job", selection: $duty) {
                        ForEach(ReturnDuty.allCases, id: \.self) { job in Text(job.title).tag(job) }
                    }.pickerStyle(.segmented)
                    SheetFact(label: "\(duty.rawValue)1", value: career.returnDepthSelection(duty, for: club), strong: true)
                        .accessibilityIdentifier("current-returner")
                    if career.clubs[club].returnerID(for: duty) != nil {
                        Button("Let coach select") { assign(nil, for: duty) }
                    }
                }
                Section("Roster") {
                    if let candidates {
                        ForEach(candidates) { row in
                            let entry = row.entry
                            Button { assign(entry.id, for: duty) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    MarketLineText(line: row.scouting, file: .athlete(entry.player))
                                    Text(entry.depth + " · " + entry.evidence).font(.subheadline).foregroundStyle(Color.secondary)
                                    if let other = entry.otherReturnEvidence { Text(other).font(.caption).foregroundStyle(Color.secondary) }
                                    if let workload = entry.workload { Text(workload).font(.caption).foregroundStyle(Color.secondary) }
                                }
                            }
                            .disabled(entry.player.weeksOut > 0 || career.clubs[club].returnerID(for: duty) == entry.id)
                            .accessibilityIdentifier("return-candidate-\(entry.id)")
                        }
                    } else { ProgressView("Loading return depth…") }
                }
            }
            .navigationTitle("Return depth").playerFiles()
            .searchable(text: $query, prompt: "Player or position")
            .onReceive(store.$career.dropFirst()) { _ in refreshRows() }
            .onDisappear(perform: refreshRows)
            .task(id: request) {
                guard loaded?.request != request,
                      let rows = await reader.rows(in: career, club: request.club),
                      !Task.isCancelled, snapshot == request.snapshot else { return }
                loaded = (request, rows)
            }
        }
    }

    private func refreshRows() {
        snapshot = UUID()
        loaded = nil
    }

    private func assign(_ id: Int?, for job: ReturnDuty) {
        store.edit(feedback: .depthChart) { try $0.setReturner(id, for: job, club: club) }
    }
}
