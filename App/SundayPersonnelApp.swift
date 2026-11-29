import SwiftUI

@main
struct SundayPersonnelApp: App {
    @StateObject private var store = FrontOffice()
    var body: some Scene {
        WindowGroup { CareerHome().environmentObject(store).tint(Color("PitchAccent")) }
    }
}

@MainActor final class FrontOffice: ObservableObject {
    @Published var career: Career?
    @Published var saves: [UUID] = []
    @Published var busy = false
    @Published var error: String?
    let disk = CareerDisk(directory: URL.applicationSupportDirectory.appending(path: "Careers"))

    func list() {
        do { saves = try disk.ids() } catch { self.error = error.localizedDescription }
    }

    func open(_ id: UUID) {
        run { [disk] in try disk.resume(id) }
    }

    func newCareer() {
        run { [disk] in
            let reproducible = ProcessInfo.processInfo.environment["SUNDAY_CAREER_SEED"].flatMap(UInt64.init)
            let career = Career(seed: reproducible ?? UInt64.random(in: .min ... .max))
            try disk.save(career)
            return (career, nil)
        }
    }

    func edit(_ action: @escaping (inout Career) throws -> Void) {
        guard let current = career else { return }
        run { [disk] in
            var next = current
            try action(&next)
            try disk.save(next)
            return (next, nil)
        }
    }

    func advanceCalendar(to week: Int) {
        guard let current = career else { return }
        run(recovering: current.id) { [disk] in
            var next = current
            try next.advance(to: week, checkpoint: { try disk.save($0) })
            return (next, nil)
        }
    }

    private func run(recovering id: UUID? = nil, _ operation: @escaping () throws -> (career: Career, notice: String?)) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                let opened = try await Task.detached(priority: .userInitiated) { try operation() }.value
                career = opened.career
                error = opened.notice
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
        }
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
                        LeagueHistoryRoom().toolbar { Button("Careers") { store.career = nil } }
                    }
                } else if let club = career.userClub {
                    ClubTabs(career: career, club: club)
                } else {
                    JobBoard(career: career)
                }
            } else {
                NavigationStack {
                    List {
                        Section {
                            Text("Sunday Personnel").font(.system(.largeTitle, design: .serif).weight(.bold))
                            Button { store.newCareer() } label: {
                                Label("Start a career", systemImage: "plus.circle.fill")
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            NavigationLink("Game guide") { GameGuide() }
                        }
                        if !store.saves.isEmpty {
                            Section("Saved careers") {
                                ForEach(store.saves, id: \.self) { id in
                                    SavedCareerRow(id: id)
                                }
                            }
                        }
                    }.navigationTitle("Careers")
                }
            }
        }
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().padding().background(.regularMaterial, in: Capsule()) } }
        .task { store.list() }
        .alert("Career update", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
}

private struct SavedCareerRow: View {
    @EnvironmentObject var store: FrontOffice
    let id: UUID
    @State private var label = "Open career"
    var body: some View {
        Button(label) { store.open(id) }
            .task(id: id) {
                let disk = store.disk
                if let title = await Task.detached(operation: { try? disk.label(for: id) }).value { label = title }
            }
    }
}

struct JobBoard: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Choose an owner you want to work for. You hire the staff, build the roster and set the depth chart. Your coaches call the games.")
                        .font(.subheadline)
                }
                ForEach(career.openings, id: \.self) { id in
                    let team = career.clubs[id]
                    let office = career.offices[id]
                    Section {
                        HStack {
                            ClubCrest(club: id).frame(width: 34,height: 34)
                            Text(team.name).font(.system(.title2, design: .serif).bold())
                        }
                        LabeledContent("Owner's mandate", value: office.mandate)
                        NavigationLink("Inspect the job") { InterviewBrief(career: career, club: id) }
                        Button {
                            store.edit { try $0.acceptJob(id) }
                        } label: {
                            Text("Accept \(team.name) job")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        LabeledContent("Last season", value: "\(career.lastSeasonWins(for: id)) wins")
                        LabeledContent("Evaluation horizon", value: "\(office.patience) season(s)")
                        if let m = career.market {
                            LabeledContent("Cap room", value: money(m.cap - m.committed(team)))
                        }
                        LabeledContent("Next draft", value: "\(career.availablePicks(id).filter { $0.year == career.year + 1 }.count) picks")
                        LabeledContent("Head coach", value: office.coach)
                        LabeledContent("Offense", value: team.plan.offense.rawValue)
                        LabeledContent("Defense", value: team.plan.defense.rawValue)
                        Text(office.reason).font(.subheadline).foregroundStyle(.secondary)
                        NavigationLink("Review roster") { DepthChart(career: career, club: id, editable: false) }
                    }
                }
            }
            .navigationTitle("Job offers")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Careers") { store.career = nil } } }
        }
    }
}

private struct InterviewBrief: View {
    let career: Career
    let club: Int
    var body: some View {
        let team = career.clubs[club]
        let owner = career.offices[club]
        List {
            Section(ClubIdentity.all[club].colorNames) { ClubKits(club: ClubIdentity.all[club]) }
            Section("Owner") {
                Text(owner.mandate).font(.headline)
                LabeledContent("Review horizon", value: "\(owner.patience) season(s)")
                if let last = owner.lastReview { Text(last) }
            }
            if let market = career.market {
                let starters = Position.allCases.flatMap { team.depth(at: $0).prefix($0.startingJobs(in: team.plan)) }
                let expiring = starters.filter { (market.contracts[$0.id]?.years ?? 0) <= 1 && market.extensions[$0.id] == nil }
                    .sorted { $0.grade > $1.grade }
                Section("Roster decisions") {
                    ForEach(career.interviewQuestions(for: club), id: \.self) { Text($0) }
                    if let top = starters.max(by: { Evaluation.grade($0, observer: club) < Evaluation.grade($1, observer: club) }) {
                        Text("The staff's highest-rated starter is \(top.position.rawValue) \(top.name), age \(top.age).")
                    }
                    if let due = expiring.first { Text("\(expiring.count) starters are nearing free agency, including \(due.position.rawValue) \(due.name).") }
                    let youngest = starters.filter { $0.age <= 24 }.count
                    LabeledContent("Starters age 24 or younger", value: String(youngest))
                }
                Section("Inherited obligations") {
                    let large = team.players.sorted { (market.contracts[$0.id]?.current ?? 0) > (market.contracts[$1.id]?.current ?? 0) }
                    ForEach(large.prefix(3)) { p in
                        if let deal = market.contracts[p.id] { LabeledContent(p.name, value: "\(money(deal.current)) · \(deal.years) yr") }
                    }
                }
            }
            Section("Next draft") {
                ForEach(career.availablePicks(club).filter { $0.year == career.year + 1 }) { pick in
                    LabeledContent("Round \(pick.round)", value: pick.original == club ? "Own pick" : "From \(career.clubs[pick.original].name)")
                }
            }
        }.navigationTitle("Job interview")
    }
}
