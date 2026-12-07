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

@MainActor final class FrontOffice: ObservableObject {
    @Published var career: Career?
    @Published var saves: [UUID] = []
    @Published var busy = false
    /// What a long operation is doing, shown beside the spinner so it never looks frozen.
    @Published var busyLabel: String?
    @Published var error: String?
    let disk = CareerDisk(directory: URL.applicationSupportDirectory.appending(path: "Careers"))
    private let impact = UIImpactFeedbackGenerator(style: .light)

    func list() {
        do { saves = try disk.ids() } catch { self.error = error.localizedDescription }
    }

    func open(_ id: UUID) {
        run { [disk] in try disk.resume(id) }
    }

    func closeCareer() {
        guard !busy else { return }
        career = nil
        disk.closeSession()
    }

    /// Files a career that can't be opened stay on the device, moved where the Files app can reach them.
    static var setAsideFolder: URL { URL.documentsDirectory.appending(path: "Damaged careers", directoryHint: .isDirectory) }

    func setAside(_ id: UUID) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                let folder = Self.setAsideFolder
                try await Task.detached(priority: .userInitiated) { [disk] in try disk.setAside(id, in: folder) }.value
                error = "Set aside. Its files are in Files, On My iPhone, Sunday Personnel, Damaged careers."
            } catch { self.error = error.localizedDescription }
            list()
            busy = false
        }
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

    // The persisted result also covers calendar actions started through confirmation sheets.
    func edit(feedback: CareerFeedback? = .careerUpdate, _ action: @escaping (inout Career) throws -> Void) {
        guard let current = career else { return }
        run(feedback: feedback) { [disk] in
            var next = current
            try action(&next)
            try disk.save(next)
            return (next, nil)
        }
    }

    func advanceCalendar(to week: Int) {
        guard let current = career else { return }
        run(recovering: current.id, feedback: .advance) { [disk] in
            var next = current
            try next.advance(to: week, checkpoint: { try disk.save($0) })
            return (next, nil)
        }
    }

    private func run(recovering id: UUID? = nil, feedback: CareerFeedback? = nil,
                     _ operation: @escaping () throws -> (career: Career, notice: String?)) {
        guard !busy else { return }
        busy = true
        // Ask iOS for time to finish when the player leaves mid-step, so the step and its save complete.
        // Saves are atomic either way: a step cut short leaves the career at its last save.
        let background = BackgroundTime()
        Task {
            defer { background.end() }
            do {
                let opened = try await Task.detached(priority: .userInitiated) { try operation() }.value
                let completed = career.map { feedback?.didComplete(from: $0, to: opened.career) == true } ?? false
                career = opened.career
                error = opened.notice
                if completed { impact.impactOccurred() }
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

/// One background-task assertion, ended once whether the work finishes or iOS runs out of time.
@MainActor private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
        id = UIApplication.shared.beginBackgroundTask(withName: "Save career") { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

enum Ink {
    static let green = Color(red: 0.065, green: 0.24, blue: 0.20)
    static let lime = Color(red: 0.77, green: 0.90, blue: 0.49)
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
        .alert("Career update", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
}

struct JobBoard: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    var body: some View {
        NavigationStack {
            List {
                if let decision = career.vacancyOwnerDecision {
                    Text(decision).font(.subheadline)
                }
                ForEach(career.openings, id: \.self) { id in
                    let team = career.clubs[id]
                    let owner = career.offices[id]
                    NavigationLink {
                        InterviewBrief(career: career, club: id)
                    } label: {
                        HStack(spacing: 12) {
                            ClubCrest(club: id).frame(width: 38, height: 38).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(team.name).font(.system(.headline, design: .serif))
                                Text(owner.condition).font(.subheadline)
                                let horizon = career.effectiveSettings.sandbox
                                    ? "Job security guaranteed" : "\(career.humanReviewHorizon(for: id))-year review"
                                Text("\(career.lastSeasonRecord(for: id)) last year · \(horizon)")
                                    .font(.footnote).foregroundStyle(.secondary)
                                if let market = career.market {
                                    Text("\(money(market.capRoom(for: team))) cap room").font(.footnote)
                                }
                            }
                        }.padding(.vertical, 4)
                    }
                    .accessibilityIdentifier("job-offer-\(id)")
                }
            }
            .navigationTitle("Job offers")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Careers") { store.closeCareer() } } }
        }
    }
}

private struct InterviewBrief: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    let club: Int
    var body: some View {
        let team = career.clubs[club]
        let owner = career.offices[club]
        let horizon = career.humanReviewHorizon(for: club)
        List {
            Section(ClubIdentity.all[club].colorNames) { ClubKits(club: ClubIdentity.all[club]) }
            Section("Owner") {
                Text(career.ownershipReport(for: club).target).font(.headline)
                LabeledContent("Review horizon", value: "\(horizon) \(horizon == 1 ? "season" : "seasons")")
                if career.effectiveSettings.sandbox { Text("Job security guaranteed") }
                LabeledContent("Last season", value: career.lastSeasonRecord(for: club))
                Text(owner.reason)
                if let last = career.ownershipReport(for: club).priorReview { Text(last) }
            }
            Section("Coaching staff") {
                LabeledContent("Head coach", value: owner.coach)
                LabeledContent("Offense", value: team.plan.offense.rawValue)
                LabeledContent("Defense", value: team.plan.defense.rawValue)
                NavigationLink("Review roster") { DepthChart(career: career, club: club, editable: false) }
            }
            if let market = career.market {
                let starters = Position.allCases.flatMap { team.depth(at: $0).prefix($0.startingJobs(in: team.plan)) }
                let expiring = starters.filter { (market.contracts[$0.id]?.years ?? 0) <= 1 && market.extensions[$0.id] == nil }
                    .sorted { career.staffGrade(of: $0, for: club) > career.staffGrade(of: $1, for: club) }
                Section("Roster outlook") {
                    // Nothing is decided at the interview. These are the first calls the job would hand the GM.
                    Text("What this staff expects the new GM to face first, by its scouting read. You make these calls after you accept.")
                        .font(.subheadline)
                        .accessibilityIdentifier("roster-outlook-intro")
                    ForEach(career.interviewBrief(for: club), id: \.self) { question in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(question.headline).font(.headline)
                            Text(question.detail)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if let top = starters.max(by: { career.staffGrade(of: $0, for: club) < career.staffGrade(of: $1, for: club) }) {
                        Text("The staff's highest-rated starter is \(career.marketLine(for: top, observer: club).text), age \(top.age).")
                    }
                    if let due = expiring.first { Text("\(expiring.count) starters are nearing free agency, including \(career.marketLine(for: due, observer: club).text).") }
                    let youngest = starters.filter { $0.age <= 24 }.count
                    LabeledContent("Starters age 24 or younger", value: String(youngest))
                }
                Section("Inherited obligations") {
                    LabeledContent("Cap room", value: money(market.capRoom(for: team)))
                    let large = team.players.sorted { (market.contracts[$0.id]?.current ?? 0) > (market.contracts[$1.id]?.current ?? 0) }
                    ForEach(large.prefix(3)) { p in
                        if let deal = market.contracts[p.id] {
                            LabeledContent(career.marketLine(for: p, observer: club).text, value: market.contractLabel(for: p.id, currentTerms: "\(money(deal.current)) · \(deal.years) yr"))
                        }
                    }
                }
            }
            let picks = career.availablePicks(club).filter { $0.year == career.year + 1 }
            Section("Next draft · \(picks.count) picks") {
                ForEach(picks) { pick in
                    LabeledContent("Round \(pick.round)", value: pick.original == club ? "Own pick" : "From \(career.clubs[pick.original].name)")
                }
            }
        }
        .navigationTitle(team.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { store.edit { try $0.acceptJob(club) } } label: {
                Text("Accept \(team.name) job").fontWeight(.semibold).prominentLabel()
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal).padding(.vertical, 6).background(.bar)
        }
    }
}
