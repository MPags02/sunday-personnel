import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let personnelCareer = UTType(exportedAs: "com.mpags02.sundaypersonnel.career", conformingTo: .data)
}

private struct CareerDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.personnelCareer]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct CareerShelf: View {
    @EnvironmentObject private var store: FrontOffice
    @State private var importing = false
    @State private var incoming: CareerDisk.Import?
    @State private var reviewing = false
    @State private var exporting = false
    @State private var document: CareerDocument?
    @State private var filename = ""
    @State private var recoveryNotice: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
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
                            SavedCareerRow(id: id) { export(id) }
                        }
                    }
                }
            }
            .navigationTitle("Careers")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Import career") { importing = true }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.personnelCareer]) { result in
            switch result {
            case .success(let url): preview(url)
            case .failure(let error): report(error)
            }
        }
        .alert(incoming?.existingTitle == nil ? "Import career?" : "Replace local career?", isPresented: $reviewing, presenting: incoming) { candidate in
            Button("Cancel", role: .cancel) { incoming = nil }
            Button(candidate.existingTitle == nil ? "Import and open" : "Replace and open",
                   role: candidate.existingTitle == nil ? nil : .destructive) {
                incoming = nil
                store.importCareer(candidate)
            }
        } message: { candidate in
            if let local = candidate.existingTitle {
                Text("Incoming: \(candidate.title)\nOn this iPhone: \(local)")
            } else {
                Text(candidate.title)
            }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .personnelCareer, defaultFilename: filename) { result in
            if case .failure(let error) = result { report(error) }
            else { store.error = recoveryNotice }
            document = nil
            recoveryNotice = nil
        }
        .fileDialogDefaultDirectory(.documentsDirectory)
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
                let copy = try await Task.detached(priority: .userInitiated) { try disk.export(id) }.value
                document = CareerDocument(data: copy.data)
                filename = copy.title.replacingOccurrences(of: " · ", with: " - ")
                recoveryNotice = copy.fromBackup ? "Exported the previous save. \(copy.title)." : nil
                exporting = true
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
                Text(label).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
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
