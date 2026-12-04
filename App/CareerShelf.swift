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
    @State private var importing = false
    @State private var incoming: CareerDisk.Import?
    @State private var reviewing = false
    @State private var exported: ExportedCareer?
    @State private var customLeague = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    // Side by side, these buttons can lose their titles in a list on iOS 26.
                    Button { store.newCareer() } label: {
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
                            SavedCareerRow(id: id) { export(id) }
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

private struct SavedCareerRow: View {
    @EnvironmentObject var store: FrontOffice
    let id: UUID
    let export: () -> Void
    @State private var label = "Open career"

    var body: some View {
        HStack {
            Button { store.open(id) } label: {
                Text(label).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            Button(action: export) {
                Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Export \(label)")
        }
        .buttonStyle(.borderless)
        .task(id: id) {
            let disk = store.disk
            if let title = await Task.detached(operation: { try? disk.label(for: id) }).value { label = title }
        }
    }
}
