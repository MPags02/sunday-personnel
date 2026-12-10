import SwiftUI
import UIKit

@main
struct SundayPersonnelApp: App {
    @StateObject private var store = FrontOffice()
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    var body: some Scene {
        WindowGroup {
            CareerHome().environmentObject(store).tint(Color("PitchAccent"))
                .disclosureGroupStyle(RowDisclosureStyle())
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}

enum CareerFeedback {
    case careerUpdate, advance, signing, draft, depthChart
    /// An offer went in, changed or was answered (#499).
    case offer

    func didComplete(from previous: Career, to current: Career) -> Bool {
        switch self {
        case .careerUpdate:
            return Self.advance.didComplete(from: previous, to: current) ||
                Self.signing.didComplete(from: previous, to: current)
        case .advance:
            return previous.year != current.year || previous.week != current.week ||
                previous.remainingPreseasonGames != current.remainingPreseasonGames
        case .draft:
            return previous.draft?.cursor != current.draft?.cursor
        case .depthChart:
            guard let id = current.userClub, previous.userClub == id else { return false }
            let old = previous.clubs[id], new = current.clubs[id]
            return old.players.map(\.id) != new.players.map(\.id) ||
                old.kickReturnerID != new.kickReturnerID || old.puntReturnerID != new.puntReturnerID
        case .offer:
            return previous.market?.offers != current.market?.offers ||
                Self.signing.didComplete(from: previous, to: current)
        case .signing:
            guard let id = current.userClub, previous.userClub == id,
                  let old = previous.market, let new = current.market else { return false }
            if new.signings?.contains(where: { $0.value.club == id && old.signings?[$0.key] != $0.value }) == true {
                return true
            }
            let oldPractice = Set((old.reserves?.practice[id] ?? []).map(\.id))
            if new.reserves?.practice[id]?.contains(where: { !oldPractice.contains($0.id) }) == true { return true }
            return current.clubs[id].players.contains { player in
                old.extensions[player.id] != new.extensions[player.id] ||
                    (new.renewedDuringRetention?.contains(player.id) == true && old.contracts[player.id] != new.contracts[player.id])
            }
        }
    }
}

/// One spring bidding round's count of other clubs' offers, by player.
struct RivalOfferRead: Equatable {
    /// The round the count belongs to. A signing, a release or a trade anywhere in the league starts a new read.
    struct Key: Equatable {
        let career: UUID
        let year, round: Int
        let agents: Int
        let rosters: [Int]

        init?(_ career: Career) {
            guard let market = career.market, market.phase == .freeAgency, career.userClub != nil else { return nil }
            self.career = career.id
            year = career.personnelYear
            round = market.round
            agents = market.freeAgents.count
            rosters = career.clubs.map(\.players.count)
        }
    }

    let key: Key
    let counts: [Int: Int]

    /// "3 other clubs are bidding", for a line beside the GM's own offer.
    static func line(_ count: Int) -> String {
        switch count {
        case 0: "No other club is bidding"
        case 1: "1 other club is bidding"
        default: "\(count) other clubs are bidding"
        }
    }
}

@MainActor final class FrontOffice: ObservableObject {
    @Published var career: Career?
    @Published var saves: [UUID] = []
    @Published var busy = false
    /// What a long operation is doing, shown beside the spinner so it never looks frozen.
    @Published var busyLabel: String?
    /// Why the last action failed. Shown under "Could not do that" (#536).
    @Published var error: String?
    /// News the career brings on opening, such as a recovered save. Shown under "Career update".
    @Published var notice: String?
    /// The line that says the last move went through (#536).
    @Published var toast: ActionToast?
    let disk = CareerDisk(directory: URL.applicationSupportDirectory.appending(path: "Careers"))
    private let impact = UIImpactFeedbackGenerator(style: .light)

    var checkpointProbeResult: String? {
        guard career != nil, ProcessInfo.processInfo.environment[CheckpointOpenProbe.fixtureKey] != nil else { return nil }
        return try? String(contentsOf: CheckpointOpenProbe.report(in: disk.directory), encoding: .utf8)
    }

    func list() {
        do {
            if let path = ProcessInfo.processInfo.environment[CheckpointOpenProbe.fixtureKey] {
                try CheckpointOpenProbe.stage(path, in: disk.directory)
            }
            saves = try disk.ids()
        } catch { self.error = error.localizedDescription }
    }

    func open(_ id: UUID) {
        guard !busy else { return }
        busyLabel = "Opening your career"
        let measure = ProcessInfo.processInfo.environment[CheckpointOpenProbe.fixtureKey] != nil
        run { [disk] in
            if measure { return try CheckpointOpenProbe.open(id, from: disk) }
            return try disk.resume(id)
        }
    }

    func closeCareer() {
        guard !busy else { return }
        career = nil
        toast = nil
        disk.closeSession()
    }

    /// Deletes a saved career from this iPhone (#537). The shelf asks first.
    func deleteCareer(_ id: UUID) {
        guard !busy, career?.id != id else { return }
        do { try disk.delete(id) } catch { self.error = error.localizedDescription }
        list()
    }

    func importCareer(_ incoming: CareerDisk.Import) {
        run { [disk] in (try disk.install(incoming, replacing: incoming.replacesLocal), nil) }
    }

    /// UI tests start from a frozen career file at a known state. It goes through the same import a player uses,
    /// and replaces any copy an earlier test left behind. Players never set this variable.
    func openFixtureIfRequested() -> Bool {
        guard let path = ProcessInfo.processInfo.environment["SUNDAY_CAREER_FIXTURE"] else { return false }
        run { [disk] in
            var data = try Data(contentsOf: URL(fileURLWithPath: path))
            if path.hasSuffix(".lzma") { data = try (data as NSData).decompressed(using: .lzma) as Data }
            let career = try disk.install(try disk.previewImport(data), replacing: true)
            return try disk.resume(career.id)
        }
        return true
    }

    func newCareer(settings: CareerSettings) {
        guard !busy else { return }
        busyLabel = "Building the league and playing last season. This can take a little while."
        run { [disk] in
            let reproducible = ProcessInfo.processInfo.environment["SUNDAY_CAREER_SEED"].flatMap(UInt64.init)
            let career = try Career.firstAppointment(seed: reproducible ?? UInt64.random(in: .min ... .max), settings: settings)
            try disk.save(career)
            return (career, nil)
        }
    }

    /// How many other clubs bid for each free agent this bidding round (#499). The read runs once a
    /// round, off the main thread, on a copy of the career. Nil until it is back.
    @Published private(set) var rivalOffers: RivalOfferRead?
    private var rivalOffersWanted: RivalOfferRead.Key?

    func readRivalOffers() {
        guard let career, let key = RivalOfferRead.Key(career), rivalOffers?.key != key, rivalOffersWanted != key else { return }
        rivalOffersWanted = key
        Task {
            let counts = await Task.detached(priority: .utility) { career.rivalOfferCounts() }.value
            guard rivalOffersWanted == key else { return }
            rivalOffers = RivalOfferRead(key: key, counts: counts)
        }
    }

    /// Other clubs with an offer in for this free agent, once this round's read is back.
    func rivalOfferCount(for player: Int) -> Int? {
        guard let career, let read = rivalOffers, RivalOfferRead.Key(career) == read.key else { return nil }
        return read.counts[player] ?? 0
    }

    // The persisted result also covers calendar actions started through confirmation sheets.
    /// `label` names a step long enough to notice (a week, a bidding round), so the wait says what is running (#533).
    /// `done` is the line shown once the move is saved ("Claim filed for Jordan Tate") (#536). A failed move shows
    /// its error instead.
    func edit(feedback: CareerFeedback? = .careerUpdate, label: String? = nil, done: String? = nil,
              _ action: @escaping (inout Career) throws -> Void) {
        guard !busy, !stepping, let current = career else { return }
        busyLabel = label
        run(feedback: feedback, done: done) { [disk] in
            var next = current
            try action(&next)
            try disk.save(next)
            return (next, nil)
        }
    }

    /// A small saved step that the screen keeps animating through, such as one pick of a live draft (#490):
    /// no spinner and the app stays usable. Other career actions wait for it.
    @Published private(set) var stepping = false
    func step(_ action: @escaping (inout Career) throws -> Void) {
        guard !busy, !stepping, let current = career else { return }
        stepping = true
        Task {
            do {
                career = try await Task.detached(priority: .userInitiated) { [disk] in
                    var next = current
                    try action(&next)
                    try disk.save(next)
                    return next
                }.value
            } catch {
                self.error = error.localizedDescription
            }
            stepping = false
        }
    }

    func advanceCalendar(to week: Int) {
        guard !busy, !stepping, let current = career else { return }
        busyLabel = "Playing the weeks ahead. Each week is saved as it finishes."
        run(recovering: current.id, feedback: .advance) { [disk] in
            var next = current
            try next.advance(to: week, checkpoint: { try disk.save($0) })
            return (next, nil)
        }
    }

    private func run(recovering id: UUID? = nil, feedback: CareerFeedback? = nil, done: String? = nil,
                     _ operation: @escaping () throws -> (career: Career, notice: String?)) {
        guard !busy, !stepping else { return }
        busy = true
        Task {
            do {
                let opened = try await Task.detached(priority: .userInitiated) { try operation() }.value
                let completed = career.map { feedback?.didComplete(from: $0, to: opened.career) == true } ?? false
                career = opened.career
                notice = opened.notice
                if let done {
                    toast = ActionToast(text: done)
                    impact.impactOccurred()
                } else if completed { impact.impactOccurred() }
            }
            catch {
                var message = error.localizedDescription
                if let id, let saved = await Task.detached(operation: { [disk] in try? disk.resume(id) }).value {
                    career = saved.career
                    if let notice = saved.notice { message += "\n" + notice }
                }
                self.error = message
            }
            list()
            busy = false
            busyLabel = nil
        }
    }
}

struct CareerHome: View {
    @EnvironmentObject var store: FrontOffice
    var body: some View {
        Group {
            if let career = store.career {
                if career.staffOffice?.retired == true {
                    NavigationStack {
                        LeagueHistoryRoom().toolbar { Button("Careers") { store.closeCareer() } }
                    }
                } else if let club = career.userClub {
                    ClubTabs(career: career, club: club)
                } else {
                    JobBoard(career: career)
                }
            } else {
                CareerShelf().welcomeTourOnFirstLaunch()
            }
        }
        .disabled(store.busy)
        .overlay {
            if store.busy {
                if let label = store.busyLabel {
                    ProgressView { Text(label).font(.subheadline).foregroundStyle(.primary).multilineTextAlignment(.center) }
                        .padding(20).frame(maxWidth: 300)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                        .accessibilityIdentifier("busy-label")
                } else {
                    ProgressView().padding().background(.regularMaterial, in: Capsule())
                }
            }
        }
        .task { if !store.openFixtureIfRequested() { store.list() } }
        .overlay(alignment: .bottomTrailing) {
            if let report = store.checkpointProbeResult {
                Text("Checkpoint measurement")
                    .font(.caption2)
                    .accessibilityLabel(Text(verbatim: report))
                    .accessibilityIdentifier("checkpoint-probe-result")
            }
        }
        .actionToasts()
        // A failed move and career news are different things, so each has its own title (#536).
        .alert(store.error != nil ? "Could not do that" : "Career update",
               isPresented: Binding(get: { store.error != nil || store.notice != nil },
                                    set: { if !$0 { store.error = nil; store.notice = nil } })) {
            Button("OK") { store.error = nil; store.notice = nil }
        } message: { Text(store.error ?? store.notice ?? "") }
    }
}

/// One club's offer on the job board, as the figures the comparison table shows.
private struct JobOffer: Identifiable {
    let id: Int
    let name, short, goal, lastYear, review, capRoom, bestRead, expiring, picks: String
    let wins, horizon, room, grade, expiringCount, pickCount: Int

    init(career: Career, club id: Int) {
        let team = career.clubs[id]
        let owner = career.offices[id]
        self.id = id
        name = team.name
        short = team.name.split(separator: " ").last.map(String.init) ?? team.name
        switch owner.targetWins {
        case 12...: goal = "Conference final"
        case 10...: goal = "Playoffs"
        case 8...: goal = "Winning record"
        default: goal = "Rebuild"
        }
        lastYear = career.lastSeasonRecord(for: id)
        wins = career.lastSeasonWins(for: id)
        horizon = career.humanReviewHorizon(for: id)
        review = career.effectiveSettings.sandbox ? "Secure" : "\(horizon) yr"
        room = career.market?.capRoom(for: team) ?? 0
        capRoom = career.market == nil ? "–" : money(room)
        let starters = Position.allCases.flatMap { team.depth(at: $0).prefix($0.startingJobs(in: team.plan)) }
        if let top = starters.max(by: { career.staffGrade(of: $0, for: id) < career.staffGrade(of: $1, for: id) }) {
            grade = career.staffGrade(of: top, for: id)
            bestRead = "\(top.position.rawValue) \(career.marketLine(for: top, observer: id).range)"
        } else {
            grade = 0
            bestRead = "–"
        }
        expiringCount = starters.filter {
            (career.market?.contracts[$0.id]?.years ?? 0) <= 1 && career.market?.extensions[$0.id] == nil
        }.count
        expiring = career.market == nil ? "–" : "\(expiringCount) starters"
        pickCount = career.availablePicks(id).filter { $0.year == career.year + 1 }.count
        picks = String(pickCount)
    }
}

struct JobBoard: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career

    private struct Line: Identifiable {
        let label: String
        let values: [String]
        let best: [Bool]
        var id: String { label }

        /// Marks the best figure of the three, unless every club has the same one.
        init(_ label: String, _ offers: [JobOffer], _ text: (JobOffer) -> String, rank: (JobOffer) -> Int = { _ in 0 }) {
            self.label = label
            values = offers.map(text)
            let scores = offers.map(rank)
            let top = scores.max() ?? 0
            best = scores.map { $0 == top && Set(scores).count > 1 }
        }
    }

    var body: some View {
        let offers = career.openings.map { JobOffer(career: career, club: $0) }
        let secure = career.effectiveSettings.sandbox
        let lines: [Line] = [
            Line("Owner goal", offers, { $0.goal }),
            Line("Last year", offers, { $0.lastYear }, rank: { $0.wins }),
            Line("Review", offers, { $0.review }, rank: { secure ? 0 : $0.horizon }),
            Line("Cap room", offers, { $0.capRoom }, rank: { $0.room }),
            Line("Best read", offers, { $0.bestRead }, rank: { $0.grade }),
            Line("Expiring", offers, { $0.expiring }, rank: { -$0.expiringCount }),
            Line("\(String(career.year + 1)) picks", offers, { $0.picks }, rank: { $0.pickCount }),
        ]
        NavigationStack {
            SetupScreen {
                if let decision = career.vacancyOwnerDecision {
                    SetupCard { Text(decision).font(.subheadline).foregroundStyle(Color.primary) }
                }
                SetupCard(padding: 10) {
                    Grid(alignment: .center, horizontalSpacing: 6, verticalSpacing: 0) {
                        GridRow {
                            Color.clear.frame(width: 1, height: 1)
                            ForEach(offers) { offer in
                                NavigationLink {
                                    InterviewBrief(career: career, club: offer.id)
                                } label: {
                                    VStack(spacing: 4) {
                                        ClubCrest(club: offer.id).frame(width: 40, height: 40)
                                        Text(verbatim: offer.short).font(.system(.subheadline, design: .serif).bold())
                                            .foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.6)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: offer.name))
                                .accessibilityIdentifier("job-offer-\(offer.id)")
                            }
                        }
                        ForEach(lines) { line in
                            Divider().gridCellUnsizedAxes(.horizontal)
                            GridRow {
                                Text(verbatim: line.label.uppercased()).font(.caption2.weight(.bold))
                                    .foregroundStyle(Color.secondary)
                                    .padding(.vertical, 8)
                                    .gridColumnAlignment(.leading)
                                ForEach(Array(line.values.enumerated()), id: \.offset) { index, value in
                                    Text(verbatim: value)
                                        .font(.footnote.weight(line.best[index] ? .heavy : .medium)).monospacedDigit()
                                        .foregroundStyle(line.best[index] ? Color.accentColor : Color.primary)
                                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                                        .frame(maxWidth: .infinity)
                                        .accessibilityLabel(Text(verbatim: "\(offers[index].short) \(line.label): \(value)\(line.best[index] ? ", best of the three" : "")"))
                                }
                            }
                        }
                        Divider().gridCellUnsizedAxes(.horizontal)
                        GridRow {
                            Color.clear.frame(width: 1, height: 1)
                            ForEach(offers) { offer in
                                NavigationLink {
                                    InterviewBrief(career: career, club: offer.id)
                                } label: {
                                    Text("Interview").font(.footnote.weight(.bold)).foregroundStyle(Color.accentColor)
                                        .lineLimit(1).minimumScaleFactor(0.7)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(Color(uiColor: .tertiarySystemFill),
                                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .padding(.top, 8)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: "Interview with \(offer.name)"))
                            }
                        }
                    }
                    Text("Bold green is the best of the three. Best read is the top starter by that club's staff.")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
            }
            .navigationTitle("Job offers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Careers") { store.closeCareer() } } }
        }
    }
}

private struct InterviewBrief: View {
    private enum Area: String, CaseIterable, Identifiable {
        case owner = "Owner", roster = "Roster", money = "Money", picks = "Picks"
        var id: Self { self }
    }

    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    @State private var area = Area.owner

    var body: some View {
        let team = career.clubs[club]
        let owner = career.offices[club]
        SetupScreen {
            SetupCard {
                ClubKits(club: ClubIdentity.all[club])
                Text(verbatim: ClubIdentity.all[club].colorNames).font(.caption).foregroundStyle(Color.secondary)
            }
            SetupHero(figures: [
                .init(label: "Owner goal", value: owner.condition),
                .init(label: "Last year", value: career.lastSeasonRecord(for: club)),
                .init(label: "Cap room", value: career.market.map { money($0.capRoom(for: team)) } ?? "–"),
            ])
            Picker("Interview area", selection: $area) {
                ForEach(Area.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("interview-areas")
            switch area {
            case .owner: ownerArea(team: team, owner: owner)
            case .roster: rosterArea(team: team)
            case .money: moneyArea(team: team)
            case .picks: picksArea
            }
        }
        .navigationTitle(team.name)
        .navigationBarTitleDisplayMode(.inline)
        .setupBar {
            Button { store.edit { try $0.acceptJob(club) } } label: {
                SetupBarLabel(title: "Accept \(team.name) job")
            }
        }
    }

    @ViewBuilder private func ownerArea(team: GameClub, owner: JobOpening) -> some View {
        let horizon = career.humanReviewHorizon(for: club)
        let report = career.ownershipReport(for: club)
        SetupCard {
            SetupKicker(title: "Target")
            Text(verbatim: report.target).font(.system(.title3, design: .serif).bold()).foregroundStyle(Color.primary)
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    SetupKicker(title: "Review after")
                    Text(verbatim: "\(horizon) \(horizon == 1 ? "season" : "seasons")")
                        .font(.subheadline.weight(.bold)).monospacedDigit()
                }
                Spacer(minLength: 8)
                HStack(spacing: 5) {
                    ForEach(0..<max(horizon, 4), id: \.self) { index in
                        Capsule().fill(index < horizon ? Color.accentColor : Color(uiColor: .tertiarySystemFill))
                            .frame(width: 24, height: 8)
                    }
                }
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            Divider()
            LabeledContent("Job security", value: career.effectiveSettings.sandbox ? "Guaranteed" : "Reviewed by the owner")
            LabeledContent("Last season", value: career.lastSeasonRecord(for: club))
            Divider()
            SetupKicker(title: "Why the job is open")
            Text(owner.reason).font(.footnote).foregroundStyle(Color.primary)
            if let last = report.priorReview { Text(last).font(.footnote).foregroundStyle(Color.primary) }
        }
        SetupHeading(title: "Coaching staff")
        SetupTileRow {
            SetupTile(value: owner.coach, label: "Head coach")
            SetupTile(value: team.plan.offense.rawValue, label: "Offense")
            SetupTile(value: team.plan.defense.rawValue, label: "Defense")
        }
    }

    private func portrait(_ player: Athlete, _ team: GameClub) -> PlayerPortrait {
        PlayerPortrait(career: career.id, player: player.id, affiliation: team.name)
    }

    @ViewBuilder private func rosterArea(team: GameClub) -> some View {
        let starters = Position.allCases.flatMap { team.depth(at: $0).prefix($0.startingJobs(in: team.plan)) }
        // Nothing is decided at the interview. These are the first calls the job would hand the GM.
        Text("Your first calls, after you accept")
            .font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
            .padding(.top, 6).padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("roster-outlook-intro")
        let calls = career.interviewBrief(for: club)
        if !calls.isEmpty {
            SetupCard {
                ForEach(Array(calls.enumerated()), id: \.offset) { index, call in
                    if index > 0 { Divider() }
                    if let player = team.players.first(where: { $0.id == call.playerID }) {
                        SetupPlayerRow(portrait: portrait(player, team), tag: call.topic,
                                       name: "\(player.position.rawValue) \(player.name)",
                                       range: career.marketLine(for: player, observer: club).range,
                                       detail: call.figures)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(call.headline).font(.subheadline.weight(.semibold))
                            Text(call.figures).font(.caption).foregroundStyle(Color.secondary)
                        }
                    }
                }
            }
        }
        if career.market != nil {
            let top = starters.max(by: { career.staffGrade(of: $0, for: club) < career.staffGrade(of: $1, for: club) })
            let expiring = starters.filter {
                (career.market?.contracts[$0.id]?.years ?? 0) <= 1 && career.market?.extensions[$0.id] == nil
            }.count
            SetupTileRow {
                if let top {
                    SetupTile(value: career.marketLine(for: top, observer: club).range,
                              label: "Top starter · \(top.position.rawValue) \(top.name), \(top.age)")
                }
                SetupTile(value: String(expiring), label: "Starters nearing free agency")
                SetupTile(value: String(starters.filter { $0.age <= 24 }.count), label: "Starters age 24 or younger")
            }
        }
        NavigationLink { DepthChart(career: career, club: club, editable: false) } label: {
            SetupLinkLabel(title: "Review roster")
        }
        .buttonStyle(.plain)
        SetupCard {
            Text("A dashed range is this club's staff read. Exact ratings show once you take the job.")
                .font(.caption).foregroundStyle(Color.secondary)
        }
    }

    @ViewBuilder private func moneyArea(team: GameClub) -> some View {
        if let market = career.market {
            let room = market.capRoom(for: team)
            let cap = market.adjustedCap(for: club)
            SetupCard {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        SetupKicker(title: "Cap room")
                        Text(verbatim: money(room)).font(.system(.title2, design: .serif).bold()).monospacedDigit()
                            .foregroundStyle(Color.primary)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 1) {
                        SetupKicker(title: "Committed")
                        Text(verbatim: "\(money(cap - room)) of \(money(cap))").font(.footnote.weight(.semibold))
                            .monospacedDigit().foregroundStyle(Color.primary)
                    }
                }
                ProgressView(value: Double(min(max(cap - room, 0), max(cap, 1))), total: Double(max(cap, 1)))
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            SetupHeading(title: "Largest contracts this year")
            let large = team.players.sorted {
                (market.contracts[$0.id]?.current ?? 0) > (market.contracts[$1.id]?.current ?? 0)
            }
            SetupCard {
                ForEach(Array(large.prefix(3).enumerated()), id: \.offset) { index, player in
                    if let deal = market.contracts[player.id] {
                        if index > 0 { Divider() }
                        SetupPlayerRow(portrait: portrait(player, team),
                                       name: "\(player.position.rawValue) \(player.name)",
                                       range: career.marketLine(for: player, observer: club).range,
                                       detail: "Age \(player.age)",
                                       trailing: market.contractLabel(for: player.id, currentTerms: "\(money(deal.current)) · \(deal.years) yr"))
                    }
                }
            }
        } else {
            SetupCard { Text("No contracts are filed yet.").font(.subheadline) }
        }
    }

    @ViewBuilder private var picksArea: some View {
        let picks = career.availablePicks(club).filter { $0.year == career.year + 1 }
        SetupHeading(title: "Next draft · \(picks.count) picks")
        HStack(spacing: 5) {
            ForEach(1...7, id: \.self) { round in
                let count = picks.filter { $0.round == round }.count
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                VStack(spacing: 0) {
                    Text("RD").font(.caption2.weight(.bold))
                    Text(verbatim: String(round)).font(.system(.title3, design: .serif).bold()).monospacedDigit()
                    Text(verbatim: count == 0 ? "none" : (count == 1 ? "1" : "x\(count)")).font(.caption.weight(.bold))
                        .monospacedDigit()
                }
                .foregroundStyle(count > 1 ? Color.white : (count == 0 ? Color.secondary : Color.primary))
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .background {
                    if count == 0 { shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
                    else { shape.fill(count > 1 ? Palette.clubGreen : Color(uiColor: .secondarySystemGroupedBackground)) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "Round \(round): \(count) \(count == 1 ? "pick" : "picks")"))
            }
        }
        SetupCard {
            ForEach(Array(picks.enumerated()), id: \.element.id) { index, pick in
                if index > 0 { Divider() }
                LabeledContent("Round \(pick.round)", value: pick.original == club ? "Own pick" : "From \(career.clubs[pick.original].name)")
            }
            if picks.isEmpty { Text("No picks in the next draft.").font(.subheadline) }
        }
    }
}
