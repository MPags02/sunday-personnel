import Combine
import SwiftUI

private extension LeagueHistoryReader {
    func openingRoster(in career: Career, for club: Int) -> Result<CampProjection, Error>? {
        guard !Task.isCancelled else { return nil }
        let result = Result { try career.campProjection(for: club) }
        return Task.isCancelled ? nil : result
    }
}

struct CutdownRoom: View {
    private struct ProjectionRequest: Equatable {
        let career: UUID
        let club: Int
        let revision: UUID
    }

    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let club: Int
    @State private var confirm = false
    @State private var approved = false
    @State private var revision = UUID()
    @State private var loaded: (request: ProjectionRequest, result: Result<CampProjection, Error>)?

    var body: some View {
        let career = store.career
        let request = career.map { ProjectionRequest(career: $0.id, club: club, revision: revision) }
        let previous = loaded.flatMap { entry in
            entry.request.career == request?.career && entry.request.club == club ? entry : nil
        }
        let projection = previous?.result
        let isCurrent = previous?.request == request
        List {
            if let career, let projection {
                switch projection {
                case .success(let plan):
                    Section {
                        LabeledContent("Projected cap room", value: money(plan.capRoom))
                        if let summary = plan.protectionSummary {
                            if plan.protectionChanges.count > 2 {
                                DisclosureGroup(summary) {
                                    ForEach(plan.protectionChanges) { change in
                                        Text("\(change.summary) · \(change.athlete.position.rawValue)")
                                    }
                                }
                            } else {
                                Text(summary)
                            }
                        }
                        NavigationLink("Return depth") { ReturnDepthRoom(club: club) }
                        if career.clubs[club].players.contains(where: { $0.weeksOut >= 2 }) {
                            NavigationLink("Injured reserve") { ReserveRoom(club: club) }
                        }
                    }
                    let groups: [CampPlayer.Decision] = [.release, .sign, .keep]
                    ForEach(groups, id: \.rawValue) { decision in
                        let players = plan.players.filter { $0.decision == decision }
                        if !players.isEmpty {
                            Section("\(decision.rawValue) · \(players.count) · \(money(players.reduce(0) { $0 + $1.capHit })) cap hit") {
                                ForEach(players) { item in
                                    let line = career.preseasonStatistics?[item.id]
                                    let kickSummary = item.athlete.position == .k && ((line?.fieldGoalAttempts ?? 0) > 0 || (line?.kickScoring?.extraPointAttempts ?? 0) > 0)
                                        ? line?.headline(at: .k) : nil
                                    RowDisclosure(headerIdentifier: "cutdown-\(item.previousWork == nil ? "player" : "worked")-\(item.id)") {
                                        // Current exhibition kicking leads, then last season's work, then the decision.
                                        if item.athlete.position == .k { Text(item.evidence) }
                                        if let previousWork = item.previousWork {
                                            Text(previousWork)
                                        }
                                        if item.athlete.position == .k {
                                            Text("\(item.role) · \(item.rosterNote)")
                                        } else {
                                            Text(item.rosterNote)
                                            Text(item.evidence)
                                        }
                                        if item.decision != .sign {
                                            Button(item.protected ? "Let staff decide" : "Protect roster spot") {
                                                store.edit { try $0.setCampProtection(item.id, keep: !item.protected) }
                                            }
                                            .accessibilityIdentifier("cutdown-protection-\(item.id)")
                                            NavigationLink("Player file") {
                                                AthleteCard(athlete: item.athlete, line: career.statistics[item.id])
                                            }
                                        }
                                    } label: {
                                        HStack {
                                            PlayerHeadshot(athlete: item.athlete, career: career, affiliation: career.clubs[club].name)
                                            VStack(alignment: .leading) {
                                                MarketLineText(line: career.marketLine(for: item.athlete, observer: club))
                                                Text("\(item.positionLabel) · \(item.protected ? "Protected" : (kickSummary ?? item.role))").font(.caption)
                                                // The money behind the decision, without opening the row.
                                                FigureStrip(items: [(label: "Cap hit", value: money(item.capHit)),
                                                                    (label: "Charge if cut", value: money(item.releaseCharge))])
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                case .failure(let error):
                    Text(error.localizedDescription)
                    ForEach(career.clubs[club].players.filter { career.campProtected?.contains($0.id) == true }) { p in
                        Button("Remove protection from \(career.nameWithOverall(p, observer: club))") { store.edit { try $0.setCampProtection(p.id, keep: false) } }
                    }
                    NavigationLink("Review cap and contracts") { PayrollRoom(club: club) }
                }
            } else if career != nil {
                ProgressView("Preparing the opening roster…")
            }
        }
            .disabled(!isCurrent || store.busy)
            .navigationTitle("Opening roster")
            .onReceive(store.$career.dropFirst()) { _ in revision = UUID() }
            .task(id: request) {
                guard let career, let request, !isCurrent,
                      let result = await LeagueHistoryReader.shared.openingRoster(in: career, for: club),
                      !Task.isCancelled, revision == request.revision else { return }
                loaded = (request, result)
            }
            .confirmationDialog("Approve staff releases and signings?", isPresented: $confirm) {
                Button("Confirm opening roster") {
                    approved = true
                    store.edit { try $0.completeCampRoster(for: club) }
                }
            }
            .onChange(of: store.busy) { prior, busy in
                if prior && !busy && approved {
                    approved = false
                    if store.error == nil { dismiss() }
                }
            }
            .toolbar {
                if case .success? = projection {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Approve") { confirm = true }
                            .disabled(!isCurrent || store.busy)
                            .accessibilityLabel("Approve proposed 53")
                            .accessibilityIdentifier("approve-cutdown")
                    }
                }
            }
    }

}

/// Training camp results (#267): the club's own players by true overall, and other clubs' camp stories as the staff reads them.
struct CampReportRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int

    var body: some View {
        List {
            if let career = store.career, let report = career.campReport, report.club == club {
                let movers = report.players.filter { $0.change != 0 }
                Section {
                    Text("\(report.movers(atLeast: 3).count) of \(report.players.count) players moved 3 or more points in camp.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if movers.isEmpty { Text("No player's overall changed in camp.") }
                    ForEach(movers) { change in
                        let athlete = career.clubs[club].players.first { $0.id == change.playerID }
                        if let athlete {
                            NavigationLink { AthleteCard(athlete: athlete, line: career.statistics[athlete.id]) } label: {
                                CampChangeRow(change: change)
                            }.accessibilityIdentifier("camp-report-\(change.playerID)")
                        } else {
                            CampChangeRow(change: change).accessibilityIdentifier("camp-report-\(change.playerID)")
                        }
                    }
                } header: { Text("Our camp · \(report.year)") }
                if !report.aroundTheLeague.isEmpty {
                    Section("Around the league · staff read") {
                        ForEach(report.aroundTheLeague) { CampChangeRow(change: $0) }
                    }
                }
            } else {
                Text("The camp report appears when training camp opens after the draft.")
            }
        }.navigationTitle("Camp report")
    }
}

private struct CampChangeRow: View {
    let change: CampChange

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(change.name) · \(change.position.rawValue) · \(change.after)").font(.headline)
                Spacer()
                Text(change.change > 0 ? "+\(change.change)" : "\(change.change)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(change.change > 0 ? Color.green : Color.red)
                    .accessibilityLabel(change.change > 0 ? "Up \(change.change)" : "Down \(-change.change)")
            }
            Text("\(change.before) to \(change.after) · \(change.reason)").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// In-season development (#268): the club's own players whose true overall moved at the latest checkpoint.
struct DevelopmentUpdateRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int

    var body: some View {
        List {
            if let career = store.career, let update = career.developmentUpdate, update.club == club {
                Section {
                    Text("Small changes from snaps, coaching and mentors. Big games alone do not change ratings.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if update.players.isEmpty { Text("No player's overall changed at this checkpoint.") }
                    ForEach(update.players) { change in
                        if let athlete = career.clubs[club].players.first(where: { $0.id == change.playerID }) {
                            NavigationLink { AthleteCard(athlete: athlete, line: career.statistics[athlete.id]) } label: {
                                CampChangeRow(change: change)
                            }.accessibilityIdentifier("development-update-\(change.playerID)")
                        } else {
                            CampChangeRow(change: change)
                        }
                    }
                } header: { Text("After \(Career.weekName(update.week))") }
            } else {
                Text("Development updates arrive after Weeks 4, 8, 12 and 16.")
            }
        }.navigationTitle("Development update")
    }
}
