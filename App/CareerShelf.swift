import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let personnelCareer = UTType(exportedAs: "com.mpags02.sundaypersonnel.career", conformingTo: .data)
}

private struct ExportedCareer: Identifiable {
    let url: URL
    let fromBackup: Bool
    var id: URL { url }

    init(data: Data, title: String, fromBackup: Bool) throws {
        let manager = FileManager.default
        let library = URL.documentsDirectory
        try manager.createDirectory(at: library, withIntermediateDirectories: true)
        let staging = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: staging, options: .atomic)
        defer { try? manager.removeItem(at: staging) }
        let separators = CharacterSet(charactersIn: "/\\:").union(.controlCharacters)
        let name = title.replacingOccurrences(of: " · ", with: " - ")
            .components(separatedBy: separators).joined(separator: "-").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        var copy = 1
        while true {
            let suffix = copy == 1 ? "" : " (\(copy))"
            let target = library.appendingPathComponent(name + suffix).appendingPathExtension("career")
            do {
                try manager.moveItem(at: staging, to: target)
                url = target
                break
            } catch {
                guard manager.fileExists(atPath: target.path) else { throw error }
                if (try? Data(contentsOf: target, options: .mappedIfSafe)) == data {
                    url = target
                    break
                }
                copy += 1
            }
        }
        self.fromBackup = fromBackup
    }
}

struct CareerShelf: View {
    @EnvironmentObject private var store: FrontOffice
    @State private var reader = CareerShelfReader()
    @State private var settingUp = false
    @State private var customLeague = false
    @State private var importing = false
    @State private var incoming: CareerDisk.Import?
    @State private var reviewing = false
    @State private var exported: ExportedCareer?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    // Side by side, these buttons can lose their titles in a list on iOS 26.
                    Button { settingUp = true } label: {
                        Label("Start a career", systemImage: "plus.circle.fill")
                    }
                    Button { importing = true } label: {
                        Label("Import career", systemImage: "square.and.arrow.down")
                    }
                    NavigationLink("Game guide") { GameGuide() }
                    NavigationLink("Appearance") { AppearanceSettings() }
                }
                if !store.saves.isEmpty {
                    Section("Saved careers") {
                        ForEach(store.saves, id: \.self) { id in
                            SavedCareerRow(id: id, reader: reader) { export(id) }
                        }
                    }
                }
            }
            .navigationTitle("Careers")
            .toolbar {
                // Kept out of the list so the shelf stays short at accessibility text sizes.
                ToolbarItem(placement: .primaryAction) {
                    Button { customLeague = true } label: {
                        Image(systemName: "slider.horizontal.3").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Start a custom league")
                    .accessibilityIdentifier("custom-league")
                }
            }
            .navigationDestination(isPresented: $customLeague) { CustomLeagueSetup() }
        }
        .sheet(isPresented: $settingUp) {
            NewCareerSetup { settings in
                settingUp = false
                store.newCareer(settings: settings)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.personnelCareer]) { result in
            switch result {
            case .success(let url): preview(url)
            case .failure(let error): report(error)
            }
        }
        .alert(incoming?.prompt ?? "Import career?", isPresented: $reviewing, presenting: incoming) { candidate in
            Button("Cancel", role: .cancel) { incoming = nil }
            Button(candidate.action,
                   role: candidate.replacesLocal ? .destructive : nil) {
                incoming = nil
                store.importCareer(candidate)
            }
        } message: { candidate in
            if candidate.replacesLocal, let local = candidate.existingTitle {
                Text("Incoming: \(candidate.title)\nOn this iPhone: \(local)")
            } else {
                Text(candidate.title)
            }
        }
        .fileDialogDefaultDirectory(.documentsDirectory)
        .sheet(item: $exported) { copy in
            NavigationStack {
                List {
                    Section("On My iPhone → Sunday Personnel") {
                        Text(copy.url.lastPathComponent).font(.headline)
                            .accessibilityIdentifier("exported-filename")
                        if copy.fromBackup { Text("Recovered from the previous checkpoint.").foregroundStyle(.secondary) }
                    }
                    ShareLink(item: copy.url) { Label("Share career", systemImage: "square.and.arrow.up") }
                }
                .navigationTitle("Career exported")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { exported = nil } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func report(_ error: Error) {
        if (error as? CocoaError)?.code != .userCancelled { store.error = error.localizedDescription }
    }

    private func preview(_ url: URL) {
        guard !store.busy else { return }
        store.busy = true
        let disk = store.disk
        Task {
            defer { store.busy = false }
            do {
                incoming = try await Task.detached(priority: .userInitiated) {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    var coordinationError: NSError?
                    var read: Result<Data, Error>?
                    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { location in
                        read = Result { try Data(contentsOf: location) }
                    }
                    if let coordinationError { throw coordinationError }
                    guard let read else { throw CocoaError(.fileReadUnknown) }
                    return try disk.previewImport(read.get())
                }.value
                reviewing = true
            } catch { report(error) }
        }
    }

    private func export(_ id: UUID) {
        guard !store.busy else { return }
        store.busy = true
        let disk = store.disk
        Task {
            defer { store.busy = false }
            do {
                exported = try await Task.detached(priority: .userInitiated) {
                    let copy = try disk.export(id)
                    return try ExportedCareer(data: copy.data, title: copy.title, fromBackup: copy.fromBackup)
                }.value
            } catch { report(error) }
        }
    }
}

private struct NewCareerSetup: View {
    @Environment(\.dismiss) private var dismiss
    @State private var settings = CareerSettings()
    let create: (CareerSettings) -> Void

    var body: some View {
        NavigationStack {
            Form {
                CareerSettingsFields(settings: $settings)
                Button("Create career") { create(settings) }
                    .fontWeight(.semibold)
            }
            .navigationTitle("New career")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct CareerSettingsFields: View {
    @Binding var settings: CareerSettings

    var body: some View {
        Section {
            Text("General manager")
                .font(.headline)
                .foregroundStyle(Color.primary)
                .accessibilityAddTraits(.isHeader)
            Picker("Difficulty", selection: $settings.difficulty) {
                ForEach(CareerDifficulty.allCases, id: \.self) { difficulty in
                    Text(difficulty.name).tag(difficulty)
                }
            }
            .accessibilityIdentifier("career-difficulty")
            Text(settings.difficulty.summary).font(.footnote)
            Toggle("Sandbox", isOn: $settings.sandbox)
                .accessibilityIdentifier("career-sandbox")
            Text("In Sandbox, owners can review your performance, but you cannot be fired.")
                .font(.footnote)
        }
    }
}

private struct SavedCareerSummary: Sendable {
    let club: Int?
    let name, checkpoint, settings: String
    let record, spokenRecord: String?

    var title: String { "\(name) · \(checkpoint)" }
    var spoken: String { [title, spokenRecord, settings].compactMap { $0 }.joined(separator: ", ") }

    init(_ career: Career) {
        club = career.userClub
        settings = career.effectiveSettings.label
        let phase = career.staffOffice?.retired == true ? "Retired" : career.calendarPeriod
        let marks = [career.isCustomLeague ? "Custom league" : nil, career.isEdited ? "Edited" : nil].compactMap { $0 }
        checkpoint = ([String(career.personnelYear), phase] + marks).joined(separator: " · ")
        if let club, career.clubs.indices.contains(club) {
            name = career.clubs[club].name
            let standings = career.standings[club]
            let recordTitle = career.personnelYear == career.year ? "Record" : "\(career.year) record"
            record = "\(recordTitle) · \(standings.label)"
            spokenRecord = "\(career.year) record. Wins \(standings.wins), losses \(standings.losses), ties \(standings.ties)."
        } else {
            name = "Job interviews"
            record = nil
            spokenRecord = nil
        }
    }
}

/// Decode one visible save at a time using a session separate from the open career.
private actor CareerShelfReader {
    func summary(for id: UUID, in directory: URL) -> SavedCareerSummary? {
        guard !Task.isCancelled, let career = try? CareerDisk(directory: directory).load(id) else { return nil }
        return SavedCareerSummary(career)
    }
}

private struct SavedCareerRow: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dynamicTypeSize) private var typeSize
    let id: UUID
    let reader: CareerShelfReader
    let export: () -> Void
    @State private var summary: SavedCareerSummary?

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Button { store.open(id) } label: {
                HStack(spacing: 10) {
                    if let club = summary?.club {
                        ClubCrest(club: club).frame(width: 36, height: 36)
                    } else {
                        Image(systemName: "person.crop.rectangle")
                            .frame(width: 36, height: 36)
                            .foregroundStyle(Color.secondary)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary?.name ?? "Open career").font(.headline)
                        if let summary {
                            Text(summary.checkpoint)
                                .font(.subheadline).foregroundStyle(Color.secondary)
                            if let record = summary.record { Text(record).font(.caption).monospacedDigit() }
                            Text(summary.settings).font(.caption).foregroundStyle(Color.secondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: summary?.spoken ?? "Open career"))
            .accessibilityIdentifier("saved-career-\(id.uuidString)")
            Button(action: export) {
                if typeSize.isAccessibilitySize {
                    Label("Export career", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                } else {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
                }
            }
            .accessibilityLabel("Export \(summary?.title ?? "Open career")")
            .accessibilityIdentifier("export-career-\(id.uuidString)")
        }
        .buttonStyle(.borderless)
        .task(id: id) {
            let loaded = await reader.summary(for: id, in: store.disk.directory)
            if !Task.isCancelled { summary = loaded }
        }
    }
}
