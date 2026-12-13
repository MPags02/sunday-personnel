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

/// The saved career the GM asked to delete, held while the shelf confirms.
private struct DoomedCareer {
    let id: UUID
    let title: String
}

struct CareerShelf: View {
    @EnvironmentObject private var store: FrontOffice
    @State private var reader = CareerShelfReader()
    @State private var settingUp = false
    @State private var importing = false
    @State private var incoming: CareerDisk.Import?
    @State private var reviewing = false
    @State private var exported: ExportedCareer?
    @State private var doomed: DoomedCareer?

    var body: some View {
        NavigationStack {
            SetupScreen {
                VStack(alignment: .leading, spacing: 2) {
                    Text("FRONT OFFICE FOOTBALL").font(.caption.weight(.bold)).foregroundStyle(Color.accentColor)
                    Text("Sunday Personnel").font(.system(.largeTitle, design: .serif).bold())
                        .foregroundStyle(Color.primary)
                }
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if !store.saves.isEmpty {
                    SetupHeading(title: "Saved careers · \(store.saves.count)")
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(store.saves, id: \.self) { id in
                            SavedCareerRow(id: id, reader: reader, export: { export(id) },
                                           delete: { doomed = DoomedCareer(id: id, title: $0) })
                        }
                    }
                }
                SetupTileRow {
                    Button { importing = true } label: { SetupLinkLabel(title: "Import career") }
                    NavigationLink { GameGuide() } label: { SetupLinkLabel(title: "Game guide") }
                    NavigationLink { AppearanceSettings() } label: { SetupLinkLabel(title: "Appearance") }
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .navigationTitle("Careers")
            .navigationBarTitleDisplayMode(.inline)
            .setupBar {
                Button { settingUp = true } label: { SetupBarLabel(title: "Start a career") }
            }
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
        // Deleting names the career and its checkpoint, and offers a copy first (#537).
        .alert(doomed.map { "Delete \($0.title)?" } ?? "Delete career?",
               isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), presenting: doomed) { career in
            Button("Delete career", role: .destructive) { store.deleteCareer(career.id) }
            Button("Export first") { export(career.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes the career and its backup from this iPhone. It cannot be undone.")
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
            SetupScreen {
                CareerSettingsFields(settings: $settings)
                // League rules (#279: salary cap and active roster steppers) go here, above the league tiles.
                SetupHeading(title: "The league")
                SetupTileRow {
                    SetupTile(value: "32", label: "Clubs")
                    SetupTile(value: "$255M", label: "Salary cap")
                    SetupTile(value: "3", label: "Job offers")
                }
            }
            .navigationTitle("New career")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .setupBar {
                Button { create(settings) } label: { SetupBarLabel(title: "Create career") }
            }
        }
    }
}

/// The two choices a new career makes: difficulty, as three cards that show what changes, and Sandbox.
struct CareerSettingsFields: View {
    @Binding var settings: CareerSettings

    var body: some View {
        SetupHeading(title: "Difficulty")
        SetupTileRow {
            ForEach(CareerDifficulty.allCases, id: \.self) { difficulty in
                DifficultyCard(difficulty: difficulty, selected: settings.difficulty == difficulty) {
                    settings.difficulty = difficulty
                }
            }
        }
        SetupHeading(title: "Job security")
        SetupCard {
            Toggle(isOn: $settings.sandbox) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sandbox").font(.headline).foregroundStyle(Color.primary)
                    Text(settings.sandbox ? "Owners review you. You cannot be fired." : "Off. Owners can dismiss you.")
                        .font(.footnote).foregroundStyle(Color.primary)
                }
            }
            .accessibilityIdentifier("career-sandbox")
        }
    }
}

/// One difficulty: a sample staff read at that scouting range, and the time owners give.
private struct DifficultyCard: View {
    let difficulty: CareerDifficulty
    let selected: Bool
    let choose: () -> Void

    private var sampleRead: String {
        switch difficulty {
        case .relaxed: "72–76"
        case .standard: "71–77"
        case .challenging: "69–79"
        }
    }

    private var ownerTime: String {
        switch difficulty {
        case .relaxed: "+1 season"
        case .standard: "Standard"
        case .challenging: "-1 season"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Button(action: choose) {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                    Text(verbatim: difficulty.name).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                RatingChip(range: sampleRead)
                SetupKicker(title: "Scout range")
                Text(verbatim: ownerTime).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                SetupKicker(title: "Owner time")
            }
            .padding(.horizontal, 6).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
            .overlay { shape.strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: difficulty.name))
        .accessibilityValue(Text(verbatim: "Sample staff read \(sampleRead). Owner time: \(ownerTime)."))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("career-difficulty-\(difficulty.rawValue)")
    }
}

/// Use the front office's disk so a full summary read also waits for career opens and imports.
private actor CareerShelfReader {
    func summary(for id: UUID, on disk: CareerDisk) -> CareerDisk.ShelfOverview? {
        guard !Task.isCancelled else { return nil }
        return try? disk.shelfOverview(for: id)
    }
}

private struct SavedCareerRow: View {
    @EnvironmentObject var store: FrontOffice
    @Environment(\.dynamicTypeSize) private var typeSize
    let id: UUID
    let reader: CareerShelfReader
    let export: () -> Void
    /// Asks the shelf to confirm deleting this career, by the title the confirmation shows.
    let delete: (String) -> Void
    @State private var summary: CareerDisk.ShelfOverview?

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Button { store.open(id) } label: {
                HStack(spacing: 10) {
                    if let club = summary?.club {
                        ClubCrest(club: club).frame(width: 44, height: 44)
                    } else {
                        Image(systemName: "person.crop.rectangle")
                            .frame(width: 44, height: 44)
                            .foregroundStyle(Color.secondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(summary?.name ?? "Open career").font(.system(.headline, design: .serif))
                        if let summary {
                            Text(summary.checkpoint).font(.caption).monospacedDigit().foregroundStyle(Color.secondary)
                            Text(summary.settings).font(.caption).foregroundStyle(Color.secondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if let record = summary?.record, let figure = record.components(separatedBy: " · ").last {
                        // "Record · 4-2" or "2026 record · 9-8": the figure large, its label small above it.
                        VStack(alignment: .trailing, spacing: 0) {
                            // Caption, not caption2: the text size audit counts the smallest style as unscalable here.
                            Text(verbatim: String(record.dropLast(figure.count + 3)).uppercased())
                                .font(.caption.weight(.bold)).foregroundStyle(Color.secondary)
                            Text(verbatim: figure).font(.system(.title2, design: .serif).bold()).monospacedDigit()
                        }
                        // The row's spoken label already says the record in words.
                        .accessibilityHidden(true)
                    }
                }
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: summary?.spoken ?? "Open career"))
            .accessibilityIdentifier("saved-career-\(id.uuidString)")
            // Side by side at every text size, so a larger size does not make the row taller.
            HStack(spacing: typeSize.isAccessibilitySize ? 16 : 0) {
            Button(action: export) {
                if typeSize.isAccessibilitySize {
                    Label("Export career", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                } else {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
                }
            }
            .accessibilityLabel("Export \(summary?.title ?? "Open career")")
            .accessibilityIdentifier("export-career-\(id.uuidString)")
            Button(role: .destructive) { delete(summary?.title ?? "this career") } label: {
                if typeSize.isAccessibilitySize {
                    Label("Delete career", systemImage: "trash").frame(minHeight: 44)
                } else {
                    Image(systemName: "trash").frame(width: 44, height: 44)
                }
            }
            .accessibilityLabel("Delete \(summary?.title ?? "career")")
            .accessibilityIdentifier("delete-career-\(id.uuidString)")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .buttonStyle(.borderless)
        .task(id: store.busy) {
            guard !store.busy, summary == nil else { return }
            let loaded = await reader.summary(for: id, on: store.disk)
            if !Task.isCancelled { summary = loaded }
        }
    }
}
