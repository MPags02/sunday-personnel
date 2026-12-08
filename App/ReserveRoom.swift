import SwiftUI

/// Injured reserve, the practice squad and pending waivers as tables (#494). Each move sits in its row.
struct ReserveRoom: View {
    private enum Tab: String, CaseIterable, Identifiable {
        case injured = "Injured reserve", practice = "Practice squad", waivers = "Waivers"
        var id: String { rawValue }
    }

    @EnvironmentObject var store: FrontOffice
    let club: Int
    @State private var tab = Tab.injured
    @State private var practiceRelease: Athlete?
    @State private var seasonReserve: Athlete?

    private static let statusColumns = [MoveColumn("Status", 76)]
    private static let hurtColumns = [MoveColumn("Out", 44)]
    private static let practiceColumns = [MoveColumn("Pot", 46), MoveColumn("Promote", 58)]

    var body: some View {
        List {
            if let career = store.career, let m = career.market {
                let lists = m.reserves ?? ReserveLists()
                let team = career.clubs[club]
                let limit = m.phase == .season ? 53 : 90
                let injured = (lists.injured[club] ?? []).sorted { $0.weeksOut < $1.weeksOut }
                let practice = lists.practice[club] ?? []
                Section {
                    MoveFigures(items: figures(career, phase: m.phase, active: team.players.count, limit: limit,
                                               injured: injured.count, practice: practice.count))
                    Picker("Reserve list", selection: $tab) {
                        ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("reserve-list")
                }
                switch tab {
                case .injured:
                    injuredRows(career, team: team, phase: m.phase, limit: limit, injured: injured)
                case .practice:
                    practiceRows(career, team: team, phase: m.phase, full: team.players.count >= limit, practice: practice)
                case .waivers:
                    Section {
                        if lists.waivers.isEmpty { Text("No pending waivers.").foregroundStyle(Color.secondary) }
                        ForEach(lists.waivers) { w in
                            WaiverWireLink(career: career, club: club, w: w)
                        }
                    } header: {
                        MoveHeader(title: "Waiver wire", chipWidth: 64, columns: WaiverWireLink.columns, trailing: 18)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Reserve lists")
        .playerFiles()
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

    private func figures(_ career: Career, phase: LeaguePhase, active: Int, limit: Int, injured: Int, practice: Int) -> [MoveFigure] {
        var items: [MoveFigure] = [(label: "Active", value: "\(active)/\(limit)"), (label: "On IR", value: String(injured))]
        if phase == .season {
            items.append((label: "Returns left", value: String(career.injuredReserveReturnsRemaining(for: club))))
        }
        items.append((label: "Practice", value: "\(practice)/\(Career.practiceSquadLimit)"))
        return items
    }

    @ViewBuilder private func injuredRows(_ career: Career, team: GameClub, phase: LeaguePhase, limit: Int, injured: [Athlete]) -> some View {
        Section {
            if injured.isEmpty { Text("No players on injured reserve.").foregroundStyle(Color.secondary) }
            ForEach(injured) { p in
                let eligibility = career.injuredReserveEligibility(for: p.id, club: club)
                let line = career.marketLine(for: p, observer: club)
                let status = reserveStatus(p, eligibility: eligibility)
                let cleared = p.weeksOut == 0 && eligibility == .eligible
                let tint: Color? = cleared ? Palette.gain : (eligibility == .seasonEnding ? Palette.alert : nil)
                NavigationLink {
                    AthleteCard(athlete: p, line: career.statistics[p.id])
                } label: {
                    MoveRow(athlete: p, career: career, affiliation: team.name, name: p.name,
                            detail: "\(p.position.rawValue) · Age \(p.age)", overall: line.range,
                            columns: Self.statusColumns, values: [shortStatus(p, eligibility: eligibility)],
                            tints: [tint])
                }
                .accessibilityLabel(line.text)
                .accessibilityValue(status)
                .accessibilityIdentifier("injured-reserve-player-\(p.id)")
                if cleared {
                    if team.players.count >= limit {
                        NavigationLink("Choose a roster spot for \(p.name)") { InjuryReturnRoom(playerID: p.id, club: club) }
                            .accessibilityIdentifier("activate-injured-reserve-\(p.id)")
                    } else {
                        let slot = career.injuryReturn(for: p.id, club: club)?.openSlot
                        Button(slot.map { "Activate \(p.name) at \($0)" } ?? "Activate \(p.name)") {
                            store.edit { try $0.activateReserve(p.id) }
                        }
                        .disabled(store.busy)
                        .accessibilityIdentifier("activate-injured-reserve-\(p.id)")
                    }
                }
            }
        } header: {
            MoveHeader(title: "Injured reserve", columns: Self.statusColumns, trailing: 18)
        }
        let hurt = team.players.filter { $0.weeksOut >= 2 }
        if [.season, .camp].contains(phase), !hurt.isEmpty {
            let designations = career.cutdownInjuryDesignationsRemaining(for: club)
            Section {
                ForEach(hurt) { p in
                    HStack(spacing: 8) {
                        MoveRow(athlete: p, career: career, affiliation: team.name, name: p.name,
                                detail: "\(p.position.rawValue) · Age \(p.age)",
                                overall: career.marketLine(for: p, observer: club).range,
                                columns: Self.hurtColumns, values: ["\(p.weeksOut) wk"], file: .athlete(p))
                        if phase == .camp {
                            Menu {
                                if p.weeksOut >= 4 && designations > 0 {
                                    Button("Designate for return · \(designations) left at cutdown") {
                                        store.edit { try $0.placeOnIR(p.id, designatingReturn: true) }
                                    }
                                }
                                Button("Place on IR for the season", role: .destructive) { seasonReserve = p }
                            } label: {
                                Text("To IR").frame(width: 44)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Place \(p.name) on IR · \(p.weeksOut) wk")
                        } else {
                            Button {
                                store.edit { try $0.placeOnIR(p.id) }
                            } label: {
                                Text("To IR").frame(width: 44)
                            }
                            .buttonStyle(.bordered)
                            .disabled(store.busy)
                            .accessibilityLabel("Place \(career.nameWithOverall(p, observer: club)) on IR · \(p.weeksOut) wk")
                            .accessibilityIdentifier("place-on-injured-reserve-\(p.id)")
                        }
                    }
                }
            } header: {
                MoveHeader(title: "Hurt, on the roster", columns: Self.hurtColumns, trailing: 76)
            }
        }
    }

    @ViewBuilder private func practiceRows(_ career: Career, team: GameClub, phase: LeaguePhase, full: Bool, practice: [Athlete]) -> some View {
        let title = career.openingPracticeRecruitment ? "Practice squad · Rival offers before kickoff" :
            (phase == .camp && career.campRecruitingNotice != nil ? "Practice squad · Active offers first" : "Practice squad")
        Section {
            if practice.isEmpty { Text("No players on the practice squad.").foregroundStyle(Color.secondary) }
            // Other clubs may sign an unprotected practice player to their 53 (#508).
            let shielded = career.practiceProtection(for: club)
            ForEach(practice) { p in
                let potential = career.potentialRead(of: p, observer: club)
                let protected = shielded.contains(p.id)
                HStack {
                    NavigationLink {
                        AthleteCard(athlete: p, line: career.statistics[p.id])
                    } label: {
                        MoveRow(athlete: p, career: career, affiliation: team.name, name: p.name,
                                detail: "\(p.position.rawValue) · Age \(p.age)",
                                mark: p.weeksOut > 0 ? "Out \(p.weeksOut) wk" : (protected ? "Protected" : (full ? "Roster full" : nil)),
                                overall: career.marketLine(for: p, observer: club).range,
                                columns: Self.practiceColumns,
                                values: [potential.peaked ? "Peak" : potential.text, "+" + money(career.practicePromotionCharge(p.id))])
                    }
                    Menu {
                        Section(career.practicePromotionLabel(p.id)) {
                            Button("Promote to active roster") { store.edit { try $0.activateReserve(p.id) } }
                                .disabled(full || p.weeksOut > 0)
                            Button("Release from practice squad", role: .destructive) { practiceRelease = p }
                        }
                        if phase == .season {
                            Section("Protected · \(shielded.count) of \(Career.practiceProtectionLimit)") {
                                Button(protected ? "Remove protection" : "Protect from other clubs") {
                                    store.edit { try $0.setPracticeProtection(p.id, protected: !protected) }
                                }
                                .disabled(!protected && shielded.count >= Career.practiceProtectionLimit)
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .buttonStyle(.borderless).accessibilityLabel("Practice squad moves for \(p.name)")
                }
            }
            if [.season, .camp].contains(phase), practice.count >= Career.practiceSquadLimit {
                Text("Practice squad full · \(practice.count)/\(Career.practiceSquadLimit)").foregroundStyle(Color.secondary)
                    .accessibilityIdentifier("practice-squad-full")
            } else if [.season, .camp].contains(phase) {
                NavigationLink("Sign a practice player · \(money(career.practiceSigningCharge))") {
                    PracticeSigningsRoom(club: club)
                }
                .accessibilityIdentifier("practice-signings")
            }
            if phase == .season {
                NavigationLink("Sign from another club's practice squad") { PracticeTargetsRoom(club: club) }
                    .accessibilityIdentifier("practice-targets")
            }
        } header: {
            MoveHeader(title: title, columns: Self.practiceColumns, trailing: 52)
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

    /// The same status in the width of a table column. The full wording stays the row's spoken value.
    private func shortStatus(_ player: Athlete, eligibility: InjuredReserveEligibility) -> String {
        switch eligibility {
        case .eligible: return player.weeksOut > 0 ? "\(player.weeksOut) wk" : "Cleared"
        case let .gamesRemaining(games):
            return player.weeksOut > games ? "\(player.weeksOut) wk" : "\(games) game\(games == 1 ? "" : "s")"
        case .seasonEnding: return "Season"
        case .clubLimit: return "Club limit"
        case .playerLimit: return "Player limit"
        }
    }
}

/// Free agents the club can add to the practice squad, as the staff reads them. One tap signs a player.
private struct PracticeSigningsRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int

    @State private var position: Position?

    private static let columns = [MoveColumn("Pot", 46), MoveColumn("Age", 30)]

    /// The staff's read of a free agent as one number, for the list order.
    private func read(_ career: Career, _ player: Athlete) -> Int {
        let report = career.proScoutingReport(for: player, observer: club)
        return report.low + report.high
    }

    var body: some View {
        List {
            if let career = store.career, let m = career.market {
                let recruitment = career.practiceRecruitment(for: club)
                let squad = m.reserves?.practice[club]?.count ?? 0
                let full = squad >= Career.practiceSquadLimit
                // Best first by the staff's read, one position at a time if the GM asks (#507).
                let listed = recruitment.available.filter { position == nil || $0.position == position }
                    .map { (player: $0, read: read(career, $0)) }
                    .sorted { ($0.read, -$0.player.id) > ($1.read, -$1.player.id) }
                    .map(\.player)
                Section {
                    PositionStrip(selection: $position, all: "All positions")
                }
                Section {
                    if full {
                        Text("Practice squad full · \(squad)/\(Career.practiceSquadLimit)").foregroundStyle(Color.secondary)
                            .accessibilityIdentifier("practice-squad-full")
                    }
                    if listed.isEmpty { Text("No free agents available.").foregroundStyle(Color.secondary) }
                    ForEach(listed) { p in
                        let line = career.marketLine(for: p, observer: club)
                        HStack(spacing: 8) {
                            row(career, p, line: line)
                            Button {
                                store.edit(feedback: .signing) { try $0.signPracticePlayer(p.id) }
                            } label: {
                                Text("Sign").frame(width: 40)
                            }
                            .buttonStyle(.bordered)
                            .disabled(store.busy || full)
                            .accessibilityLabel("Sign \(line.text)")
                            .accessibilityIdentifier("sign-practice-\(p.id)")
                        }
                    }
                } header: {
                    MoveHeader(title: "Free agent · \(money(career.practiceSigningCharge)) each", chipWidth: 64,
                               columns: Self.columns, trailing: 72)
                }
                if !recruitment.waiting.isEmpty {
                    Section {
                        ForEach(m.freeAgents.filter { recruitment.waiting.contains($0.id) }.sorted { $0.name < $1.name }) { p in
                            row(career, p, line: career.marketLine(for: p, observer: club))
                        }
                    } header: {
                        MoveHeader(title: "Waiting for active offers · \(recruitment.waiting.count)", chipWidth: 64, columns: Self.columns)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Practice signings")
        .playerFiles()
    }

    private func row(_ career: Career, _ p: Athlete, line: MarketLine) -> MoveRow {
        let potential = career.potentialRead(of: p, observer: club)
        return MoveRow(athlete: p, career: career, affiliation: "Free agent", name: p.name, detail: p.position.rawValue,
                       overall: line.range, chipWidth: 64, columns: Self.columns,
                       values: [potential.peaked ? "Peak" : potential.text, String(p.age)], file: .athlete(p))
    }
}

struct InjuryReturnRoom: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dismiss) private var dismiss
    let playerID, club: Int
    @State private var position: Position?
    @State private var pending: InjuryReturnReview.Exit?

    private static let columns = [MoveColumn("Dead", 54), MoveColumn("Room after", 64)]

    var body: some View {
        Group {
            if let career = store.career, let review = career.injuryReturn(for: playerID, club: club) {
                let team = career.clubs[club]
                List {
                    Section {
                        MoveRow(athlete: review.player, career: career, affiliation: team.name, name: review.player.name,
                                detail: "\(review.player.position.rawValue) · Age \(review.player.age)", mark: "Cleared",
                                overall: career.marketLine(for: review.player, observer: club).range,
                                file: .athlete(review.player))
                        MoveFigures(items: [(label: "Before injury", value: review.priorRank.map { "\(review.player.position.rawValue)\($0)" } ?? "–"),
                                            (label: "Active roster", value: "\(review.active)/\(review.limit)")])
                        if !review.currentDepth.isEmpty { Text(review.currentDepth).font(.footnote).foregroundStyle(Color.secondary) }
                    }
                    if review.full {
                        let positions = Position.allCases.filter { pos in review.options.contains { $0.release.player.position == pos } }
                        let group = position ?? (positions.contains(review.player.position) ? review.player.position : positions.first)
                        Section {
                            Picker("Position", selection: Binding(get: { group }, set: { position = $0 })) {
                                ForEach(positions) { pos in Text(pos.rawValue).tag(Optional(pos)) }
                            }
                            ForEach(review.options.filter { $0.release.player.position == group }) { exit in
                                Button { pending = exit } label: {
                                    MoveRow(athlete: exit.release.player, career: career, affiliation: team.name,
                                            name: exit.release.player.name,
                                            detail: "\(exit.release.player.position.rawValue)\(exit.release.rank) · Age \(exit.release.player.age)",
                                            overall: exit.release.overall.replacingOccurrences(of: " OVR", with: ""),
                                            columns: Self.columns, values: [money(exit.guarantee), money(exit.roomAfter)],
                                            tints: [nil, exit.roomAfter < 0 ? Palette.alert : nil],
                                            file: .athlete(exit.release.player))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(store.busy || exit.roomAfter < 0)
                                .accessibilityLabel(exit.release.label)
                                .accessibilityValue("\(money(exit.guarantee)) retained, \(money(exit.roomAfter)) room after")
                            }
                            if review.options.isEmpty { Text("No eligible roster spot.").foregroundStyle(Color.secondary) }
                        } header: {
                            MoveHeader(title: "Release for this roster spot", columns: Self.columns)
                        }
                    } else {
                        Button(review.openSlot.map { "Activate \(review.player.name) at \($0)" } ?? "Activate \(review.player.name)") {
                            store.edit { try $0.activateReserve(playerID) }
                        }
                            .disabled(store.busy)
                    }
                }
                .listStyle(.plain)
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
        .playerFiles()
        .onChange(of: store.career?.clubs[club].players.contains { $0.id == playerID }) { _, active in
            if active == true { dismiss() }
        }
    }
}

/// One player on the waiver wire: the staff's read, his old club and this season's salary. The club's own
/// waived player opens his file; anyone else opens the claim.
private struct WaiverWireLink: View {
    static let columns = [MoveColumn("Salary", 56)]
    let career: Career
    let club: Int
    let w: WaiverPlayer

    var body: some View {
        let former = career.clubs[w.formerClub].name
        NavigationLink {
            if w.formerClub == club {
                AthleteCard(athlete: w.athlete, line: career.statistics[w.id])
            } else { WaiverClaimRoom(waiver: w, club: club) }
        } label: {
            MoveRow(athlete: w.athlete, career: career, affiliation: former, name: w.athlete.name,
                    detail: "\(w.athlete.position.rawValue) · Age \(w.athlete.age) · \(former)",
                    mark: w.claims.contains(club) ? "Claim filed" : nil,
                    overall: career.marketLine(for: w.athlete, observer: club).range, chipWidth: 64,
                    columns: Self.columns, values: [money(w.contract.current)])
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }.accessibilityIdentifier(w.formerClub == club ? "own-waiver-\(w.id)" : "waiver-\(w.id)")
    }
}

struct WeeklyWaiverRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int
    private enum Category: String, CaseIterable { case available = "Available", claimed = "Claimed", cleared = "Cleared" }
    @State private var category = Category.available

    var body: some View {
        List {
            if let career = store.career {
                let report = career.weeklyWaiverReport
                let team = career.clubs[club]
                Section {
                    MoveFigures(items: figures(career, team: team, filed: report.available.filter { $0.claims.contains(club) }.count))
                    Picker("Wire activity", selection: $category) {
                        ForEach(Category.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                }
                switch category {
                case .available:
                    Section {
                        ForEach(report.available) { w in WaiverWireLink(career: career, club: club, w: w) }
                        if report.available.isEmpty { Text("No players on waivers.").foregroundStyle(Color.secondary) }
                    } header: {
                        MoveHeader(title: "Available this week · \(report.available.count)", chipWidth: 64,
                                   columns: WaiverWireLink.columns, trailing: 18)
                    }
                case .claimed: results("Claimed", report.claimed, career)
                case .cleared: results("Cleared waivers", report.cleared, career)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Waiver wire report")
        .playerFiles()
    }

    private func figures(_ career: Career, team: GameClub, filed: Int) -> [MoveFigure] {
        var items: [MoveFigure] = []
        if let priority = career.waiverPriority.firstIndex(of: club) {
            items.append((label: "Priority", value: "\(priority + 1) of \(career.clubs.count)"))
        }
        if let market = career.market {
            items.append((label: "Active", value: "\(team.players.count)/\(market.phase == .season ? 53 : 90)"))
            items.append((label: "Cap room", value: money(market.capRoom(for: team))))
        }
        items.append((label: "Claims in", value: String(filed)))
        return items
    }

    private func results(_ title: String, _ rows: [WeeklyWaiverReport.Result], _ career: Career) -> some View {
        let people = career.currentPersonnel()
        return Section {
            ForEach(rows) { row in
                let found = people[row.playerID ?? -1]
                let route = [row.clubs, row.period].filter { !$0.isEmpty }.joined(separator: " · ")
                MoveRow(athlete: found?.player, career: career, affiliation: found.map { career.moveAffiliation($0.club) } ?? "",
                        name: found?.player.name ?? row.name,
                        detail: found.map { "\($0.player.position.rawValue) · \(route)" } ?? route,
                        overall: found.map { career.marketLine(for: $0.player, observer: club).range }, chipWidth: 64,
                        file: found.map { PlayerFileTarget.athlete($0.player) } ?? row.playerID.map { PlayerFileTarget.player($0) })
            }
            if rows.isEmpty { Text("None reported.").foregroundStyle(Color.secondary) }
        } header: {
            MoveHeader(title: "\(title) · \(rows.count)", chipWidth: 64)
        }
    }
}

private struct WaiverClaimRoom: View {
    @EnvironmentObject var store: FrontOffice
    let playerID, club: Int
    @State private var releasing: Int?

    private static let columns = [MoveColumn("Dead", 54), MoveColumn("Healthy", 52)]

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
        .playerFiles()
    }

    private func claimForm(_ career: Career, _ w: WaiverPlayer) -> some View {
        let options = career.releaseOptions(for: w.athlete, club: club)
        let chosen = options.first { $0.id == releasing }
        let room = try? career.waiverRoom(w, for: club, releasing: releasing)
        let filed = w.claims.contains(club)
        let line = career.marketLine(for: w.athlete, observer: club)
        let former = career.clubs[w.formerClub].name
        let team = career.clubs[club]
        let affordable = room?.allSatisfy { $0 >= 0 } == true
        let reason = room == nil ? "Pick a player to release to make room." :
            (affordable ? (chosen.map { "\($0.player.name) is released only if you win." } ?? "Claims settle in wire order.")
                        : "Not enough cap room for this claim.")
        return List {
            Section {
                NavigationLink {
                    AthleteCard(athlete: w.athlete, line: career.statistics[w.id])
                } label: {
                    MoveRow(athlete: w.athlete, career: career, affiliation: former, name: w.athlete.name,
                            detail: "\(w.athlete.position.rawValue) · Age \(w.athlete.age) · \(former)",
                            overall: line.range, chipWidth: 64)
                }
                .accessibilityLabel(line.text)
                MoveFigures(items: claimFigures(career, w))
                if filed {
                    let agreed = w.releasing(for: club)
                    let name = team.players.first { $0.id == agreed }.map { career.nameWithOverall($0, observer: club) }
                    Text(name.map { "Filed · Release \($0) on award" } ?? (agreed == nil ? "Filed · Open spot" : "Filed · Release unavailable"))
                        .accessibilityIdentifier("filed-waiver-release")
                    Button("Withdraw claim") {
                        store.edit { try $0.withdrawClaim(w.id) }
                        releasing = nil
                    }.disabled(store.busy)
                }
            }
            Section {
                ForEach(0..<max(w.salaries.count, room?.count ?? 0), id: \.self) { i in
                    let salary = w.salaries.indices.contains(i) ? w.salaries[i] : 0
                    let after = room.flatMap { $0.indices.contains(i) ? $0[i] : nil }
                    HStack(spacing: 6) {
                        Text(verbatim: "\(String(career.personnelYear + i))\(i >= w.contract.years && i < w.salaries.count ? " · Extension" : "")")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: money(salary)).frame(width: 70, alignment: .trailing)
                        Text(verbatim: after.map { money($0) } ?? "–").fontWeight(.semibold)
                            .foregroundStyle((after ?? 0) < 0 ? Palette.alert : Color.primary)
                            .frame(width: 96, alignment: .trailing)
                    }
                    .font(.subheadline).monospacedDigit()
                    .accessibilityElement(children: .combine)
                }
            } header: {
                MoveHeader(title: career.market?.phase.preparesNextSeason == true ? "After roster reserves" : "If awarded",
                           chip: nil, columns: [MoveColumn("Salary", 70), MoveColumn("Cap room after", 96)])
            }
            Section {
                Button { releasing = nil } label: {
                    spot(selected: releasing == nil) {
                        Text("Use an open spot").font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Use an open spot")
                .accessibilityAddTraits(releasing == nil ? .isSelected : [])
                .accessibilityIdentifier("waiver-release")
                if releasing != nil, chosen == nil { Text("Agreed release unavailable").foregroundStyle(Color.secondary) }
                ForEach(options) { option in
                    Button { releasing = option.id } label: {
                        spot(selected: releasing == option.id) {
                            MoveRow(athlete: option.player, career: career, affiliation: team.name, name: option.player.name,
                                    detail: "\(option.player.position.rawValue)\(option.rank) · Age \(option.player.age)",
                                    overall: option.overall.replacingOccurrences(of: " OVR", with: ""),
                                    columns: Self.columns,
                                    values: [money(option.charges.reduce(0, +)), "\(option.healthyAfter) \(option.player.position.rawValue)"],
                                    file: .athlete(option.player))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label)
                    .accessibilityValue("\(money(option.charges.reduce(0, +))) outgoing guarantee, \(option.healthyAfter) healthy after")
                    .accessibilityAddTraits(releasing == option.id ? .isSelected : [])
                }
            } header: {
                MoveHeader(title: "Release if awarded", columns: Self.columns)
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Text(verbatim: reason).font(.footnote).foregroundStyle(Color.secondary)
                Button {
                    let selected = releasing
                    store.edit { try $0.claim(w.id, releasing: selected) }
                } label: {
                    Text(filed ? "Update claim" : "File claim").fontWeight(.semibold).prominentLabel()
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.busy || !affordable)
            }
            .padding(.horizontal).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.regularMaterial)
        }
    }

    private func claimFigures(_ career: Career, _ w: WaiverPlayer) -> [MoveFigure] {
        var items: [MoveFigure] = []
        if let priority = career.waiverPriority.firstIndex(of: club) {
            items.append((label: "Our priority", value: "\(priority + 1) of \(career.clubs.count)"))
        }
        items.append((label: "Guarantee taken on", value: money(w.remainingGuarantee)))
        items.append((label: "Years", value: String(w.salaries.count)))
        return items
    }

    /// A release choice with its selection mark, tappable across the whole row.
    private func spot<Content: View>(selected: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .accessibilityHidden(true)
            content()
        }
        .contentShape(Rectangle())
    }
}

/// Unprotected players on other clubs' practice squads, whom the GM may sign to his active roster (#508).
private struct PracticeTargetsRoom: View {
    @EnvironmentObject var store: FrontOffice
    let club: Int

    @State private var position: Position?

    private static let columns = [MoveColumn("Pot", 46), MoveColumn("Age", 30)]

    var body: some View {
        List {
            if let career = store.career, let m = career.market {
                let full = career.clubs[club].players.count >= 53
                let room = m.capRoom(for: career.clubs[club])
                // Best first by the staff's read: these are other clubs' players (#237).
                let listed = career.practiceTargets(for: club).filter { position == nil || $0.player.position == position }
                    .map { (target: $0, report: career.proScoutingReport(for: $0.player, observer: club)) }
                    .sorted { ($0.report.low + $0.report.high, -$0.target.id) > ($1.report.low + $1.report.high, -$1.target.id) }
                    .map(\.target)
                Section {
                    PositionStrip(selection: $position, all: "All positions")
                }
                Section {
                    if full {
                        Text("Active roster full · open a spot to sign a player").foregroundStyle(Color.secondary)
                            .accessibilityIdentifier("practice-targets-roster-full")
                    }
                    if listed.isEmpty { Text("No unprotected practice players.").foregroundStyle(Color.secondary) }
                    ForEach(listed) { target in
                        let p = target.player
                        let line = career.marketLine(for: p, observer: club)
                        let potential = career.potentialRead(of: p, observer: club)
                        let charge = career.practiceSigningToActiveCharge(p.id)
                        HStack(spacing: 8) {
                            MoveRow(athlete: p, career: career, affiliation: career.clubs[target.owner].name, name: p.name,
                                    detail: "\(p.position.rawValue) · \(career.clubNickname(target.owner)) · +\(money(charge))",
                                    overall: line.range, chipWidth: 64, columns: Self.columns,
                                    values: [potential.peaked ? "Peak" : potential.text, String(p.age)], file: .athlete(p))
                            Button {
                                store.edit(feedback: .signing) { try $0.signFromPracticeSquad(p.id) }
                            } label: {
                                Text("Sign").frame(width: 40)
                            }
                            .buttonStyle(.bordered)
                            .disabled(store.busy || full || charge > room)
                            .accessibilityLabel("Sign \(line.text) to the active roster")
                            .accessibilityIdentifier("sign-practice-target-\(p.id)")
                        }
                    }
                } header: {
                    MoveHeader(title: "Signs to your 53 · protected players are not listed", chipWidth: 64,
                               columns: Self.columns, trailing: 72)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Other practice squads")
        .playerFiles()
    }
}
