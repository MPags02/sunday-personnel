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
    @State private var pending: MoveConfirmation?
    @State private var approved = false
    @State private var group: CampPlayer.Decision?
    @State private var revision = UUID()
    @State private var loaded: (request: ProjectionRequest, result: Result<CampProjection, Error>)?

    private static let columns = [MoveColumn("Cap hit"), MoveColumn("Dead if cut", 72)]

    var body: some View {
        let career = store.career
        let request = career.map { ProjectionRequest(career: $0.id, club: club, revision: revision) }
        let previous = loaded.flatMap { entry in
            entry.request.career == request?.career && entry.request.club == club ? entry : nil
        }
        List {
            if let career, let previous {
                if previous.request != request { ProgressView("Updating the opening roster…") }
                switch previous.result {
                case .success(let plan):
                    planRows(career, plan)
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
        .listStyle(.plain)
        .disabled(request.map { !canAct(on: $0) } ?? true)
        .navigationTitle("Opening roster").playerFiles()
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            pending = nil
        }
        .task(id: request) {
            guard let career, let request, loaded?.request != request,
                  let result = await LeagueHistoryReader.shared.openingRoster(in: career, for: club),
                  !Task.isCancelled, revision == request.revision else { return }
            loaded = (request, result)
        }
        .onChange(of: store.busy) { prior, busy in
            if prior && !busy && approved {
                approved = false
                if store.error == nil { dismiss() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let previous, case .success(let plan) = previous.result {
                approveBar(plan, request: previous.request)
                    .disabled(!canAct(on: previous.request))
            }
        }
    }

    private func canAct(on request: ProjectionRequest) -> Bool {
        loaded?.request == request && store.career?.id == request.career
            && request.club == club && request.revision == revision && !store.busy && !store.stepping
    }

    /// The figures, the Cut / Sign / Keep switch and the chosen group as one table.
    @ViewBuilder private func planRows(_ career: Career, _ plan: CampProjection) -> some View {
        let team = career.clubs[club]
        let releases = plan.players.filter { $0.decision == .release }
        let signings = plan.players.filter { $0.decision == .sign }
        let shown = group ?? (releases.isEmpty ? CampPlayer.Decision.keep : CampPlayer.Decision.release)
        let players = plan.players.filter { $0.decision == shown }
        let changed = Set(plan.protectionChanges.map { $0.athlete.id })
        Section {
            MoveFigures(items: [(label: "Cuts", value: String(releases.count)),
                                (label: "Signings", value: String(signings.count)),
                                (label: "Cap room", value: money(plan.capRoom)),
                                (label: "Dead money", value: money(releases.reduce(0) { $0 + $1.releaseCharge }))])
            Picker("Staff decision", selection: Binding(get: { shown }, set: { group = $0 })) {
                Text("Cut").tag(CampPlayer.Decision.release)
                Text("Sign").tag(CampPlayer.Decision.sign)
                Text("Keep").tag(CampPlayer.Decision.keep)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("cutdown-group")
            ForEach(plan.protectionChanges) { change in
                Text(verbatim: "Staff change · \(change.summary) · \(change.athlete.position.rawValue)").font(.footnote)
            }
            NavigationLink("Kick and punt returners") { ReturnDepthRoom(club: club) }
            if team.players.contains(where: { $0.weeksOut >= 2 }) {
                NavigationLink("Injured reserve") { ReserveRoom(club: club) }
            }
        }
        Section {
            ForEach(players) { item in
                playerRow(career, team, item, changed: changed.contains(item.id))
            }
            if players.isEmpty { Text("No players in this group.").foregroundStyle(Color.secondary) }
        } header: {
            MoveHeader(title: "\(players.count) · \(money(players.reduce(0) { $0 + $1.capHit })) cap hit",
                       chipWidth: shown == .sign ? 64 : 44, columns: Self.columns, trailing: 18)
        }
    }

    @ViewBuilder private func playerRow(_ career: Career, _ team: GameClub, _ item: CampPlayer, changed: Bool) -> some View {
        let film = career.preseasonStatistics?[item.id]
        let depth = team.depth(at: item.athlete.position)
        let rank = depth.firstIndex(where: { $0.id == item.id })
            .map { "\(item.athlete.position.rawValue) \($0 + 1) of \(depth.count)" } ?? item.positionLabel
        let line = career.marketLine(for: item.athlete, observer: club)
        RowDisclosure(headerIdentifier: "cutdown-\(item.previousWork == nil ? "player" : "worked")-\(item.id)") {
            FigureStrip(items: [(label: "Preseason snaps", value: String(film?.snaps ?? 0)),
                                (label: "Camp depth", value: rank),
                                (label: "Role", value: item.role)])
            // Last season's dated work, then this camp's evidence.
            if let previousWork = item.previousWork { Text(previousWork).font(.footnote) }
            Text(item.evidence).font(.footnote).foregroundStyle(Color.secondary)
            if item.decision == .release { Text(item.rosterNote).font(.footnote).foregroundStyle(Color.secondary) }
            if item.decision != .sign {
                Button(item.protected ? "Let staff decide" : "Protect roster spot") {
                    store.edit { try $0.setCampProtection(item.id, keep: !item.protected) }
                }
                .disabled(store.busy)
                .accessibilityIdentifier("cutdown-protection-\(item.id)")
                NavigationLink("Player file") {
                    AthleteCard(athlete: item.athlete, line: career.statistics[item.id])
                }
            }
        } label: {
            MoveRow(athlete: item.athlete, career: career, affiliation: team.name, name: item.athlete.name,
                    detail: "\(item.positionLabel) · Age \(item.athlete.age)",
                    mark: item.protected ? "Protected" : (changed ? "Staff change" : nil),
                    overall: line.range, chipWidth: item.decision == .sign ? 64 : 44, columns: Self.columns,
                    values: [money(item.capHit), item.decision == .sign ? "" : money(item.releaseCharge)],
                    file: .athlete(item.athlete))
        }
    }

    /// The pinned approval: the roster count and cap room the plan leaves, and the one button that files it.
    private func approveBar(_ plan: CampProjection, request: ProjectionRequest) -> some View {
        let count = plan.players.filter { $0.decision != .release }.count
        return VStack(spacing: 6) {
            Text(verbatim: "\(count) on the roster · \(money(plan.capRoom)) cap room")
                .font(.footnote).foregroundStyle(Color.secondary)
            Button {
                guard canAct(on: request) else { return }
                pending = MoveConfirmation(
                    title: "Opening roster",
                    summary: "The staff's releases and signings go through and the roster is set for the opener.",
                    figures: [(label: "On the roster", value: String(count)), (label: "Cap room", value: money(plan.capRoom))],
                    confirm: "Confirm opening roster", keep: "Keep working"
                ) {
                    guard canAct(on: request) else { return }
                    approved = true
                    store.edit(done: "Opening roster approved") { try $0.completeCampRoster(for: club) }
                }
            } label: {
                Text("Approve opening roster").fontWeight(.semibold).prominentLabel().frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(store.busy)
            .accessibilityLabel("Approve opening roster")
            .accessibilityIdentifier("approve-cutdown")
            .confirmsMove($pending)
        }
        .padding(.horizontal).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }
}

/// Training camp in one screen (#494): the position battles, the club's own camp movers by true overall
/// (#267), and other clubs' camp stories as the staff reads them.
struct TrainingCampRoom: View {
    enum Tab: String, CaseIterable, Identifiable {
        case battles = "Battles", ours = "Our camp", league = "League"
        var id: String { rawValue }
    }

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var tab: Tab
    @State private var position: Position = .qb

    private static let battleColumns = [MoveColumn("Pot", 46), MoveColumn("Snaps", 40), MoveColumn("Staff", 40)]

    init(club: Int, tab: Tab) {
        self.club = club
        _tab = State(initialValue: tab)
    }

    var body: some View {
        List {
            if let career = store.career {
                let report = career.campReport.flatMap { $0.club == club ? $0 : nil }
                let tabs = Tab.allCases.filter { $0 != .battles || career.market?.phase == .camp }
                let shown = tabs.contains(tab) ? tab : Tab.ours
                Section {
                    if let report {
                        MoveFigures(items: [(label: "In camp", value: String(report.players.count)),
                                            (label: "Rated up", value: String(report.players.filter { $0.change > 0 }.count)),
                                            (label: "Rated down", value: String(report.players.filter { $0.change < 0 }.count)),
                                            (label: "Moved 3+", value: String(report.movers(atLeast: 3).count))])
                    }
                    Picker("Camp view", selection: Binding(get: { shown }, set: { tab = $0 })) {
                        ForEach(tabs) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("camp-view")
                    if shown == .battles { PositionStrip(selection: $position) }
                }
                switch shown {
                case .battles:
                    battles(career)
                case .ours:
                    changes(career, report?.players.filter { $0.change != 0 }, own: true,
                            empty: "No player's overall changed in camp.")
                case .league:
                    changes(career, report?.aroundTheLeague, own: false, empty: "No camp stories from other clubs.")
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Training camp").playerFiles()
    }

    @ViewBuilder private func battles(_ career: Career) -> some View {
        let team = career.clubs[club]
        let depth = team.depth(at: position)
        let plan = try? career.campProjection(for: club)
        let calls = Dictionary((plan?.players ?? []).map { ($0.id, $0.decision) }, uniquingKeysWith: { first, _ in first })
        Section {
            ForEach(Array(depth.enumerated()), id: \.element.id) { index, p in
                let potential = career.potentialRead(of: p, observer: club)
                let call = calls[p.id]
                NavigationLink {
                    AthleteCard(athlete: p, line: career.statistics[p.id])
                } label: {
                    MoveRow(athlete: p, career: career, affiliation: team.name, name: p.name,
                            detail: "\(position.rawValue)\(index + 1) · Age \(p.age)",
                            overall: career.marketLine(for: p, observer: club).range, columns: Self.battleColumns,
                            values: [potential.peaked ? "Peak" : potential.text,
                                     String(career.preseasonStatistics?[p.id]?.snaps ?? 0),
                                     call == .release ? "Cut" : (call == nil ? "" : "Keep")],
                            tints: [nil, nil, call == .release ? Palette.alert : Palette.gain] as [Color?])
                }
                .accessibilityIdentifier("camp-battle-\(p.id)")
            }
            NavigationLink("Set the depth chart") { DepthChart(career: career, club: club, editable: true) }
            NavigationLink("Review contracts and cuts") { PayrollRoom(club: club) }
        } header: {
            MoveHeader(title: "\(depth.count) for \(position.rosterSize) spots", columns: Self.battleColumns, trailing: 18)
        }
    }

    @ViewBuilder private func changes(_ career: Career, _ rows: [CampChange]?, own: Bool, empty: String) -> some View {
        if let rows {
            Section {
                RatingChangeRows(career: career, club: club, changes: rows, own: own, identifier: "camp-report")
                if rows.isEmpty { Text(verbatim: empty).foregroundStyle(Color.secondary) }
            } header: {
                MoveHeader(title: own ? "Player" : "Player · staff read", chip: "Now", chipIndex: 1,
                           columns: RatingChangeRows.columns, trailing: own ? 18 : 0)
            }
        } else {
            Text("The camp report appears when training camp opens after the draft.")
        }
    }
}

/// The camp report link on Office opens training camp on the club's own movers.
struct CampReportRoom: View {
    let club: Int

    var body: some View { TrainingCampRoom(club: club, tab: .ours) }
}

/// Rating changes as table rows: before, the new overall and the change, with the staff's short reason
/// under the name. The club's own players open their file; other clubs' players are the staff's read.
struct RatingChangeRows: View {
    static let columns = [MoveColumn("Was", 32), MoveColumn("Chg", 34)]
    let career: Career
    let club: Int
    let changes: [CampChange]
    let own: Bool
    let identifier: String

    var body: some View {
        let roster = career.clubs[club].players
        let people = own ? [:] : career.currentPersonnel()
        ForEach(changes) { change in
            let found = people[change.playerID]
            let athlete = own ? roster.first(where: { $0.id == change.playerID }) : found?.player
            let home = found.map { career.moveAffiliation($0.club) } ?? career.clubs[club].name
            let row = MoveRow(athlete: athlete, career: career, affiliation: home, name: change.name,
                              detail: (own ? "" : "\(home) · ") + "\(change.position.rawValue) · Age \(change.age)",
                              note: change.reason, overall: String(change.after), read: !own, chipIndex: 1,
                              columns: Self.columns,
                              values: [String(change.before), change.change > 0 ? "+\(change.change)" : String(change.change)],
                              tints: [Color.secondary, change.change > 0 ? Palette.gain : Palette.alert])
            if own, let athlete {
                NavigationLink { AthleteCard(athlete: athlete, line: career.statistics[athlete.id]) } label: { row }
                    .accessibilityIdentifier("\(identifier)-\(change.playerID)")
            } else {
                row.accessibilityIdentifier("\(identifier)-\(change.playerID)")
            }
        }
    }
}

/// In-season development (#268): the club's own players whose true overall moved at the latest checkpoint.
struct DevelopmentUpdateRoom: View {
    private enum Filter: String, CaseIterable, Identifiable {
        case all = "All", up = "Up", down = "Down"
        var id: String { rawValue }
    }

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var filter = Filter.all

    var body: some View {
        List {
            if let career = store.career, let update = career.developmentUpdate, update.club == club {
                let rows = update.players.filter { filter == .all || (filter == .up) == ($0.change > 0) }
                Section {
                    MoveFigures(items: [(label: "Checkpoint", value: Career.weekName(update.week)),
                                        (label: "Rated up", value: String(update.players.filter { $0.change > 0 }.count)),
                                        (label: "Rated down", value: String(update.players.filter { $0.change < 0 }.count))])
                    Picker("Show", selection: $filter) {
                        ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("development-filter")
                }
                Section {
                    RatingChangeRows(career: career, club: club, changes: rows, own: true, identifier: "development-update")
                    if rows.isEmpty { Text("No player's overall changed at this checkpoint.").foregroundStyle(Color.secondary) }
                } header: {
                    MoveHeader(title: "Player", chip: "Now", chipIndex: 1, columns: RatingChangeRows.columns, trailing: 18)
                }
            } else {
                Text("Development updates arrive after Weeks 4, 8, 12 and 16.")
            }
        }
        .listStyle(.plain)
        .navigationTitle("Development update").playerFiles()
    }
}
