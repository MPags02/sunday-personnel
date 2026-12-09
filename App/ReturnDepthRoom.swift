import SwiftUI

struct ReturnDepthRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var duty: ReturnDuty = .kickoff
    @State private var query = ""

    var body: some View {
        if let career = store.career {
            let candidates = career.returnDepthCandidates(duty, for: club).filter {
                query.isEmpty || $0.player.name.localizedCaseInsensitiveContains(query)
                    || $0.depth.localizedCaseInsensitiveContains(query)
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
                    ForEach(candidates) { entry in
                        Button { assign(entry.id, for: duty) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                MarketLineText(line: career.marketLine(for: entry.player, observer: club), file: .athlete(entry.player))
                                Text(entry.depth + " · " + entry.evidence).font(.subheadline).foregroundStyle(Color.secondary)
                                if let other = entry.otherReturnEvidence { Text(other).font(.caption).foregroundStyle(Color.secondary) }
                                if let workload = entry.workload { Text(workload).font(.caption).foregroundStyle(Color.secondary) }
                            }
                        }
                        .disabled(entry.player.weeksOut > 0 || career.clubs[club].returnerID(for: duty) == entry.id)
                        .accessibilityIdentifier("return-candidate-\(entry.id)")
                    }
                }
            }.navigationTitle("Return depth").playerFiles()
                .searchable(text: $query, prompt: "Player or position")
        }
    }

    private func assign(_ id: Int?, for job: ReturnDuty) {
        store.edit(feedback: .depthChart) { try $0.setReturner(id, for: job, club: club) }
    }
}
