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
        run { [disk] in try disk.load(id) }
    }

    func newCareer() {
        run { [disk] in
            let career = Career(seed: UInt64.random(in: .min ... .max))
            try disk.save(career)
            return career
        }
    }

    func edit(_ action: @escaping (inout Career) throws -> Void) {
        guard let current = career else { return }
        run { [disk] in
            var next = current
            try action(&next)
            try disk.save(next)
            return next
        }
    }

    func advanceCalendar(to week: Int) {
        guard let current = career else { return }
        run(recovering: current.id) { [disk] in
            var next = current
            try next.advance(to: week, checkpoint: { try disk.save($0) })
            return next
        }
    }

    private func run(recovering id: UUID? = nil, _ operation: @escaping () throws -> Career) {
        guard !busy else { return }
        busy = true
        Task {
            do { career = try await Task.detached(priority: .userInitiated) { try operation() }.value }
            catch {
                if let id, let saved = await Task.detached(operation: { [disk] in try? disk.load(id) }).value { career = saved }
                self.error = error.localizedDescription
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
                            Button("Start a career", systemImage: "plus.circle.fill") { store.newCareer() }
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
                if let game = await Task.detached(operation: { try? disk.load(id) }).value {
                    let club = game.userClub.map { game.clubs[$0].name } ?? "Job interviews"
                    label = "\(club) · \(game.year) · \(game.weekName)"
                }
            }
    }
}

struct JobBoard: View {
    @EnvironmentObject var store: FrontOffice
    let career: Career
    var body: some View {
        NavigationStack {
            List {
                ForEach(career.openings, id: \.self) { id in
                    let team = career.clubs[id]
                    let office = career.offices[id]
                    Section {
                        Text(team.name).font(.system(.title2, design: .serif).bold())
                        LabeledContent("Owner's mandate", value: office.mandate)
                        LabeledContent("Last season", value: "\(office.lastWins) wins")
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
                        Button("Accept \(team.name) job") { store.edit { try $0.acceptJob(id) } }.fontWeight(.semibold)
                    }
                }
            }
            .navigationTitle("Job offers")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Careers") { store.career = nil } } }
        }
    }
}
