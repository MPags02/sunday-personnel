import Combine
import SwiftUI

struct ReserveRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var practiceRelease: Athlete?
    @State private var seasonReserve: Athlete?
    var body: some View {
        List {
            if let career = store.career, let m = career.market {
                let lists = m.reserves ?? ReserveLists()
                Section("Injured reserve") {
                    let players = (lists.injured[club] ?? []).sorted { $0.weeksOut < $1.weeksOut }
                    if m.phase == .season {
                        LabeledContent("IR returns remaining", value: String(career.injuredReserveReturnsRemaining(for: club)))
                    }
                    if players.isEmpty { Text("No players on injured reserve.").foregroundStyle(.secondary) }
                    ForEach(players) { p in
                        let eligibility = career.injuredReserveEligibility(for: p.id, club: club)
                        let title = career.marketLine(for: p, observer: club).text
                        let status = reserveStatus(p, eligibility: eligibility)
                        NavigationLink {
                            AthleteCard(athlete: p, line: career.statistics[p.id])
                        } label: {
                            LabeledContent(title, value: status)
                        }
                        .accessibilityLabel(title)
                        .accessibilityValue(status)
                        .accessibilityIdentifier("injured-reserve-player-\(p.id)")
                        if p.weeksOut == 0 && eligibility == .eligible {
                            if career.clubs[club].players.count >= (m.phase == .season ? 53 : 90) {
                                NavigationLink("Choose a roster spot for \(p.name)") { InjuryReturnRoom(playerID: p.id, club: club) }
                                    .accessibilityIdentifier("activate-injured-reserve-\(p.id)")
                            } else {
                                let slot = career.injuryReturn(for: p.id, club: club)?.openSlot
                                Button(slot.map { "Activate \(p.name) at \($0)" } ?? "Activate \(p.name)") {
                                    store.edit { try $0.activateReserve(p.id) }
                                }
                                .accessibilityIdentifier("activate-injured-reserve-\(p.id)")
                            }
                        }
                    }
                    if [.season, .camp].contains(m.phase) {
                        let designations = career.cutdownInjuryDesignationsRemaining(for: club)
                        ForEach(career.clubs[club].players.filter { $0.weeksOut >= 2 }) { p in
                            if m.phase == .camp {
                                Menu("Place \(p.name) on IR · \(p.weeksOut) wk") {
                                    if p.weeksOut >= 4 && designations > 0 {
                                        Button("Designate for return · \(designations) left at cutdown") {
                                            store.edit { try $0.placeOnIR(p.id, designatingReturn: true) }
                                        }
                                    }
                                    Button("Place on IR for the season", role: .destructive) { seasonReserve = p }
                                }
                            } else {
                                Button("Place \(career.nameWithOverall(p, observer: club)) on IR · \(p.weeksOut) wk") {
                                    store.edit { try $0.placeOnIR(p.id) }
                                }
                                .accessibilityIdentifier("place-on-injured-reserve-\(p.id)")
                            }
                        }
                    }
                }
                let practiceTitle = career.openingPracticeRecruitment ? "Practice squad · Rival offers before kickoff" :
                    (m.phase == .camp && career.campRecruitingNotice != nil ? "Practice squad · Active offers first" : "Practice squad")
                Section(practiceTitle) {
                    ForEach(lists.practice[club] ?? []) { p in
                        let full = career.clubs[club].players.count >= (m.phase == .season ? 53 : 90)
                        let status = p.weeksOut > 0 ? " · " + (career.injuryStatus(of: p)?.short ?? "Out \(p.weeksOut) wk") : (full ? " · Active roster full" : "")
                        HStack {
                            NavigationLink {
                                AthleteCard(athlete: p, line: career.statistics[p.id])
                            } label: {
                                VStack(alignment: .leading) {
                                    MarketLineText(line: career.marketLine(for: p, observer: club))
                                    Text("\(career.practicePromotionLabel(p.id))\(status)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Menu {
                                Button("Promote to active roster") { store.edit { try $0.activateReserve(p.id) } }
                                    .disabled(full || p.weeksOut > 0)
                                Button("Release from practice squad", role: .destructive) { practiceRelease = p }
                            } label: { Image(systemName: "ellipsis.circle") }
                            .buttonStyle(.borderless).accessibilityLabel("Practice squad moves for \(p.name)")
                        }
                    }
                    if [.season,.camp].contains(m.phase) {
                        NavigationLink("Sign a practice player · \(money(career.practiceSigningCharge))") {
                            let recruitment = career.practiceRecruitment(for: club)
                            List {
                                if !recruitment.waiting.isEmpty {
                                    DisclosureGroup("Waiting for active offers · \(recruitment.waiting.count)") {
                                        ForEach(m.freeAgents.filter { recruitment.waiting.contains($0.id) }.sorted { $0.name < $1.name }) { p in
                                            MarketLineText(line: career.marketLine(for: p, observer: club))
                                        }
                                    }
                                }
                                ForEach(recruitment.available.sorted { $0.name < $1.name }) { p in
                                    Button {
                                        store.edit(feedback: .signing) { try $0.signPracticePlayer(p.id) }
                                    } label: {
                                        LabeledContent(career.marketLine(for: p, observer: club).text, value: "Age \(p.age)")
                                    }
                                }
                            }.navigationTitle("Practice signings")
                        }
                    }
                }
                Section("Waiver wire") {
                    if lists.waivers.isEmpty { Text("No pending waivers.").foregroundStyle(.secondary) }
                    ForEach(lists.waivers) { w in
                        WaiverWireLink(career: career, club: club, w: w, line: career.marketLine(for: w.athlete, observer: club))
                    }
                }
            }
        }.navigationTitle("Reserve lists")
            .screenHelp(.injuredReserve, .practiceSquad, .waivers)
            .alert("Release from practice squad?", isPresented: Binding(get: { practiceRelease != nil }, set: { if !$0 { practiceRelease = nil } }), presenting: practiceRelease) { player in
                Button("Release \(player.name)", role: .destructive) { store.edit { try $0.releasePracticePlayer(player.id) } }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Place on IR for the season?", isPresented: Binding(
                get: { seasonReserve != nil }, set: { if !$0 { seasonReserve = nil } }
            ), presenting: seasonReserve) { player in
                Button("Place \(player.name) on IR", role: .destructive) { store.edit { try $0.placeOnIR(player.id) } }
            } message: { player in
                Text("\(player.name) will miss the rest of the season.")
            }
    }

    private func reserveStatus(_ player: Athlete, eligibility: InjuredReserveEligibility) -> String {
        switch eligibility {
        case .eligible: return player.weeksOut > 0 ? "\(player.weeksOut) wk recovery" : "Cleared"
        case let .gamesRemaining(games):
            let wait = "\(games) game\(games == 1 ? "" : "s") before eligible"
            return player.weeksOut > 0 ? "\(player.weeksOut) wk recovery · \(wait)" : wait
        case .seasonEnding: return "Out for the season"
        case .clubLimit: return "Club return limit reached"
        case .playerLimit: return "Player return limit reached"
        }
    }
}

struct InjuryReturnRoom: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let playerID, club: Int
    @State private var position: Position?
    @State private var pending: InjuryReturnReview.Exit?

    var body: some View {
        Group {
            if let career = store.career, let review = career.injuryReturn(for: playerID, club: club) {
                List {
                    Section {
                        MarketLineText(line: career.marketLine(for: review.player, observer: club))
                        if let rank = review.priorRank {
                            LabeledContent("Before injury", value: "\(review.player.position.rawValue)\(rank)")
                        }
                        LabeledContent("Active roster", value: "\(review.active) / \(review.limit)")
                        if !review.currentDepth.isEmpty { Text(review.currentDepth).font(.subheadline) }
                    } header: { Text("Medically cleared") }
                    if review.full {
                        let positions = Position.allCases.filter { pos in review.options.contains { $0.release.player.position == pos } }
                        let group = position ?? (positions.contains(review.player.position) ? review.player.position : positions.first)
                        Section("Release for this roster spot") {
                            Picker("Position", selection: Binding(get: { group }, set: { position = $0 })) {
                                ForEach(positions) { pos in Text(pos.rawValue).tag(Optional(pos)) }
                            }
                            ForEach(review.options.filter { $0.release.player.position == group }) { exit in
                                Button { pending = exit } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(exit.release.label).font(.headline)
                                        Text("\(money(exit.guarantee)) retained · \(money(exit.roomAfter)) room after")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }.disabled(store.busy || exit.roomAfter < 0)
                            }
                            if review.options.isEmpty { Text("No eligible roster spot.").foregroundStyle(.secondary) }
                        }
                    } else {
                        Button(review.openSlot.map { "Activate \(review.player.name) at \($0)" } ?? "Activate \(review.player.name)") {
                            store.edit { try $0.activateReserve(playerID) }
                        }
                            .disabled(store.busy)
                    }
                }
                .alert("Release and activate?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), presenting: pending) { exit in
                    Button("Release \(exit.release.player.name)", role: .destructive) {
                        store.edit { try $0.activateReserve(playerID, releasing: exit.id) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { exit in
                    Text("\(review.player.name) returns at \(exit.returnSlot).\n\(exit.depthAfter)\n\(money(exit.guarantee)) stays guaranteed. \(money(exit.roomAfter)) cap room after.")
                }
            } else { Text("This player is no longer awaiting a return.") }
        }
        .navigationTitle("Return from IR").navigationBarTitleDisplayMode(.inline)
        .onChange(of: store.career?.clubs[club].players.contains { $0.id == playerID }) { _, active in
            if active == true { dismiss() }
        }
    }
}

private struct WaiverWireLink: View {
    let career: Career
    let club: Int
    let w: WaiverPlayer
    let line: MarketLine?
    var body: some View {
        NavigationLink {
            if w.formerClub == club {
                AthleteCard(athlete: w.athlete, line: career.statistics[w.id])
            } else { WaiverClaimRoom(waiver: w, club: club) }
        } label: {
            VStack(alignment: .leading) {
                if let line {
                    MarketLineText(line: line)
                } else {
                    Text(w.athlete.name).font(.headline)
                }
                Text("\(career.clubs[w.formerClub].name) · \(money(w.contract.current))")
                    .font(.subheadline).foregroundStyle(.secondary)
                if w.claims.contains(club) { Text("Claim filed").font(.caption).accessibilityHidden(true) }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityValue(w.claims.contains(club) ? "Claim filed" : "")
        .accessibilityIdentifier(w.formerClub == club ? "own-waiver-\(w.id)" : "waiver-\(w.id)")
    }
}

private enum WeeklyWaiverCategory: String, CaseIterable {
    case available = "Available", claimed = "Claimed", cleared = "Cleared"

    func results(in report: WeeklyWaiverReport) -> [WeeklyWaiverReport.Result] {
        switch self {
        case .available: []
        case .claimed: report.claimed
        case .cleared: report.cleared
        }
    }
}

private actor WeeklyWaiverReader {
    struct Read {
        let report: WeeklyWaiverReport?
        let lines: [Int: MarketLine]
    }

    func read(in career: Career, club: Int, category: WeeklyWaiverCategory, report existing: WeeklyWaiverReport?) -> Read? {
        guard !Task.isCancelled else { return nil }
        let report: WeeklyWaiverReport?
        let players: [Athlete]
        switch category {
        case .available:
            report = existing
            players = (career.market?.reserves?.waivers ?? []).map(\.athlete)
        case .claimed, .cleared:
            let weekly = existing ?? career.weeklyWaiverReport
            report = weekly
            let ids = Set(category.results(in: weekly).compactMap(\.playerID))
            if ids.isEmpty {
                players = []
            } else {
                let people = career.currentPersonnel()
                players = ids.sorted().compactMap { people[$0]?.player }
            }
        }

        var lines: [Int: MarketLine] = [:]
        for athlete in players {
            guard !Task.isCancelled else { return nil }
            lines[athlete.id] = career.marketLine(for: athlete, observer: club)
        }
        return Read(report: report, lines: lines)
    }
}

struct WeeklyWaiverRoom: View {
    private struct Request: Equatable {
        let revision, career: UUID
        let category: WeeklyWaiverCategory
    }

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var category = WeeklyWaiverCategory.available
    @State private var revision = UUID()
    @State private var report: WeeklyWaiverReport?
    @State private var prepared: [WeeklyWaiverCategory: [Int: MarketLine]] = [:]
    @State private var reader = WeeklyWaiverReader()

    var body: some View {
        let request = store.career.map { Request(revision: revision, career: $0.id, category: category) }
        List {
            if let career = store.career {
                Picker("Wire activity", selection: $category) {
                    ForEach(WeeklyWaiverCategory.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)

                switch category {
                case .available:
                    let waivers = career.market?.reserves?.waivers ?? []
                    Section("Available this week · \(waivers.count)") {
                        ForEach(waivers) { w in
                            WaiverWireLink(career: career, club: club, w: w, line: prepared[.available]?[w.id])
                        }
                        if waivers.isEmpty { Text("No players on waivers.").foregroundStyle(.secondary) }
                    }
                case .claimed, .cleared:
                    if let report, let lines = prepared[category] {
                        results(category == .claimed ? "Claimed" : "Cleared waivers", category.results(in: report), lines: lines)
                    } else {
                        ProgressView("Loading waiver results…")
                    }
                }
            }
        }
        .navigationTitle("Waiver wire report")
        .onReceive(store.$career.dropFirst()) { _ in
            revision = UUID()
            report = nil
            prepared.removeAll()
        }
        .task(id: request) {
            guard let request, let career = store.career, career.id == request.career, prepared[request.category] == nil,
                  let result = await reader.read(in: career, club: club, category: request.category, report: report),
                  !Task.isCancelled, revision == request.revision, category == request.category else { return }
            report = result.report
            prepared[request.category] = result.lines
        }
    }

    private func results(_ title: String, _ rows: [WeeklyWaiverReport.Result], lines: [Int: MarketLine]) -> some View {
        Section("\(title) · \(rows.count)") {
            ForEach(rows) { row in
                VStack(alignment: .leading) {
                    if let line = row.playerID.flatMap({ lines[$0] }) {
                        MarketLineText(line: line)
                    } else { Text(row.name).font(.headline) }
                    Text([row.clubs, row.period].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if rows.isEmpty { Text("None reported.").foregroundStyle(.secondary) }
        }
    }
}

private struct WaiverClaimRoom: View {
    @EnvironmentObject var store: FrontOffice
    let playerID, club: Int
    @State private var releasing: Int?

    init(waiver: WaiverPlayer, club: Int) {
        playerID = waiver.id
        self.club = club
        _releasing = State(initialValue: waiver.releasing(for: club))
    }

    var body: some View {
        Group {
            if let career = store.career, let w = career.market?.reserves?.waivers.first(where: { $0.id == playerID }) {
                claimForm(career, w)
            } else { List { Text("This waiver has settled. See the transaction wire for the result.") } }
        }
        .navigationTitle("Waiver claim")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func claimForm(_ career: Career, _ w: WaiverPlayer) -> some View {
        let options = career.releaseOptions(for: w.athlete, club: club)
        let chosen = options.first { $0.id == releasing }
        let room = try? career.waiverRoom(w, for: club, releasing: releasing)
        let filed = w.claims.contains(club)
        return List {
            Section {
                NavigationLink(career.marketLine(for: w.athlete, observer: club).text) { AthleteCard(athlete: w.athlete, line: career.statistics[w.id]) }
                if let priority = career.waiverPriority.firstIndex(of: club) {
                    LabeledContent("Waiver priority", value: "\(priority + 1) of \(career.clubs.count)")
                }
                LabeledContent("Inherited guarantee", value: money(w.remainingGuarantee))
                if filed {
                    let agreed = w.releasing(for: club)
                    let name = career.clubs[club].players.first { $0.id == agreed }.map { career.nameWithOverall($0, observer: club) }
                    Text(name.map { "Filed · Release \($0) on award" } ?? (agreed == nil ? "Filed · Open spot" : "Filed · Release unavailable"))
                        .accessibilityIdentifier("filed-waiver-release")
                    Button("Withdraw claim") {
                        store.edit { try $0.withdrawClaim(w.id) }
                        releasing = nil
                    }.disabled(store.busy)
                }
            }
            Section("Roster spot") {
                Picker("Release if awarded", selection: $releasing) {
                    Text("Use an open spot").tag(Optional<Int>.none)
                    if let releasing, chosen == nil { Text("Agreed release unavailable").tag(Optional(releasing)) }
                    ForEach(options) { option in Text(option.label).tag(Optional(option.id)) }
                }.pickerStyle(.navigationLink).accessibilityIdentifier("waiver-release")
                if let chosen {
                    LabeledContent("Outgoing guarantee", value: money(chosen.charges.reduce(0, +)))
                    LabeledContent("Healthy \(chosen.player.position.rawValue) after claim", value: "\(chosen.healthyAfter)")
                } else if room == nil { Text("Choose a corresponding release to make room.").foregroundStyle(.secondary) }
            }
            Section {
                ForEach(0..<max(w.salaries.count, room?.count ?? 0), id: \.self) { i in
                    VStack(alignment: .leading) {
                        let salary = w.salaries.indices.contains(i) ? w.salaries[i] : 0
                        LabeledContent("\(String(career.personnelYear + i))\(i >= w.contract.years && i < w.salaries.count ? " · Extension" : "")", value: money(salary))
                        if let room { Text("\(money(room[i])) cap room").foregroundStyle(room[i] < 0 ? Color.red : .secondary) }
                    }
                }
            } header: {
                Text(career.market?.phase.preparesNextSeason == true ? "Salary and room after roster reserves" : "Salary and cap room after award")
            } footer: {
                Text("The release takes effect only if you win. Claims settle in wire order.")
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(filed ? "Update claim" : "File claim") {
                    let selected = releasing
                    store.edit { try $0.claim(w.id, releasing: selected) }
                }.disabled(store.busy || room?.allSatisfy { $0 >= 0 } != true)
            }
        }
    }
}
