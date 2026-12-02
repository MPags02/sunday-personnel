import SwiftUI

struct CutdownRoom: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let club: Int
    @State private var confirm = false
    @State private var approved = false

    var body: some View {
        List {
            if let career = store.career {
                switch Result(catching: { try career.campProjection(for: club) }) {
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
                        Button("Approve proposed 53") { confirm = true }
                        NavigationLink("Return depth") { ReturnDepthRoom(club: club) }
                    }
                    let groups: [CampPlayer.Decision] = [.release, .sign, .keep]
                    ForEach(groups, id: \.rawValue) { decision in
                        let players = plan.players.filter { $0.decision == decision }
                        if !players.isEmpty {
                            Section("\(decision.rawValue) · \(players.count)") {
                                ForEach(players) { item in
                                    let line = career.preseasonStatistics?[item.id]
                                    let kickSummary = item.athlete.position == .k && ((line?.fieldGoalAttempts ?? 0) > 0 || (line?.kickScoring?.extraPointAttempts ?? 0) > 0)
                                        ? line?.headline(at: .k) : nil
                                    DisclosureGroup {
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
                                        LabeledContent("Opening cap hit", value: money(item.capHit))
                                        LabeledContent("Cap charge if released", value: money(item.releaseCharge))
                                        if item.decision != .sign {
                                            Button(item.protected ? "Let staff decide" : "Protect roster spot") {
                                                store.edit { try $0.setCampProtection(item.id, keep: !item.protected) }
                                            }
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
                                            }
                                        }
                                    }.accessibilityIdentifier("cutdown-\(item.previousWork == nil ? "player" : "worked")-\(item.id)")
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
            }
        }.navigationTitle("Opening roster")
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
    }

}
