import Foundation
import Dispatch
#if canImport(CryptoKit)
import CryptoKit
#endif

public struct CareerDisk {
    fileprivate typealias PlayerHistory = [Int: [PlayerSeason]]

    // Apple builds can identify the validated primary without holding its serialized bytes in memory.
    #if canImport(CryptoKit)
    private typealias PrimarySignature = SHA256.Digest
    #else
    private typealias PrimarySignature = Data
    #endif

    private static func primarySignature(of data: Data) -> PrimarySignature {
        #if canImport(CryptoKit)
        return SHA256.hash(data: data)
        #else
        return data
        #endif
    }

    fileprivate enum LeagueGameVaultFormat {
        case legacy, indexed
    }

    private struct FiledLeagueGamePages: Decodable {
        let leagueGames: [Int: ArchivedLeagueGames]
    }

    fileprivate enum VaultPayload {
        case page(CareerArchivePage)
        case blocks(SeasonVaultBlocks)

        init(_ raw: Data) {
            if let blocks = SeasonVaultBlocks.storing(raw) {
                self = .blocks(blocks)
            } else {
                self = .page(CareerArchivePage.storing(raw))
            }
        }

        var page: CareerArchivePage? {
            if case .page(let page) = self { return page }
            return nil
        }

        var chunks: SeasonVaultBlocks? {
            if case .blocks(let blocks) = self { return blocks }
            return nil
        }

        func read() throws -> Data {
            switch self {
            case .page(let page): return try page.read()
            case .blocks(let blocks): return try blocks.read()
            }
        }
    }

    fileprivate struct HistoryCache {
        let records: PlayerHistory
        let pages: [CareerArchivePage]
        var vault: SeasonVault? = nil
        var vaultPayload: VaultPayload? = nil
        var vaultFilmIsFiled = false
        var vaultTransactionsAreFiled = false
        var vaultMedicalIsFiled = false
        var vaultProspectsAreFiled = false
        var vaultLeagueGameFormat = LeagueGameVaultFormat.legacy
        var retired: [Int: FiledPlayerSeasons] = [:]
        var retiredPage: RetiredHistoryPage? = nil
        // Only rows still decoded in the caller's career, such as a career opened in an older format.
        var legacyRetiredRows: PlayerHistory = [:]
    }

    /// Keep retirees' binary player files together for autosave. Check the stored bytes before
    /// opening an index so corrupt history can still recover from the previous checkpoint.
    fileprivate struct RetiredHistoryPage: Codable {
        let payload: Data
        let checksum: UInt64
        var expandedSize: Int?

        init(_ records: [Int: FiledPlayerSeasons], encoder: PropertyListEncoder) throws {
            let page = CareerArchivePage.storing(try encoder.encode(records))
            payload = page.bytes
            expandedSize = page.expandedSize
            checksum = CareerArchivePage.checksum(of: payload)
        }

        func read(with decoder: PropertyListDecoder) throws -> [Int: FiledPlayerSeasons] {
            guard CareerArchivePage.checksum(of: payload) == checksum else { throw CocoaError(.fileReadCorruptFile) }
            let page = CareerArchivePage(payload, expandedSize: expandedSize)
            return try decoder.decode([Int: FiledPlayerSeasons].self, from: page.read())
        }
    }

    /// Film, playoff books, league game logs and transactions from seasons before the current one.
    /// They no longer change, so autosave encodes them once and reuses the bytes until they do.
    struct SeasonVault: Codable, Equatable {
        var cutoff = 0
        var film: [FilmEntry] = []
        var filedFilm: [FilmEntry.Filed]?
        var playoffBooks: [PlayoffGameBook] = []
        var leagueGames: [Int: ArchivedLeagueGames] = [:]
        var transactions: [Int: [LeagueTransaction]] = [:]
        var filedTransactions: [Int: FiledTransactionYear]?
        var injuries: [Int: [InjuryRecord]] = [:]
        var filedMedical: [Int: FiledMedicalReports]?
        var retirees: [RetiredPlayer] = []
        var draftClasses: [Int: Prospect] = [:]
        var filedDraftClasses: [Int: FiledDraftProspect]?

        var hasIndexedGameLogs: Bool { leagueGames.values.contains(where: \.hasIndexedCounts) }

        var isEmpty: Bool {
            film.isEmpty && (filedFilm?.isEmpty ?? true) && playoffBooks.isEmpty && leagueGames.isEmpty && transactions.isEmpty
                && (filedTransactions?.isEmpty ?? true) && injuries.isEmpty && (filedMedical?.isEmpty ?? true) && retirees.isEmpty && draftClasses.isEmpty && (filedDraftClasses?.isEmpty ?? true)
        }

        /// Moves every completed season out of `career`, keeping the order of the archives.
        /// With a `template` from the same season, the same records move again, so the vault only changes
        /// when one of them does. A report that closes during the season waits for the next season's vault.
        static func split(_ career: inout Career, like template: SeasonVault? = nil) -> SeasonVault {
            let cutoff = career.year
            let shape = template?.cutoff == cutoff ? template : nil
            var vault = SeasonVault()
            vault.cutoff = cutoff
            func count<T>(_ items: [T], kept: Int?, past: (T) -> Bool) -> Int {
                kept.map { min($0, items.count) } ?? items.prefix(while: past).count
            }
            if let film = career.filmArchive {
                let moved = count(film, kept: shape?.film.count) { $0.year < cutoff }
                vault.film = Array(film.prefix(moved))
                career.filmArchive = Array(film.dropFirst(moved))
            }
            if let books = career.otherPlayoffBooks {
                let moved = count(books, kept: shape?.playoffBooks.count) { $0.year < cutoff }
                vault.playoffBooks = Array(books.prefix(moved))
                career.otherPlayoffBooks = Array(books.dropFirst(moved))
            }
            if let games = career.leagueGameSeasons {
                let past: (Int) -> Bool = shape.map { kept in { kept.leagueGames[$0] != nil } } ?? { $0 < cutoff }
                vault.leagueGames = games.filter { past($0.key) }
                career.leagueGameSeasons = games.filter { !past($0.key) }
            }
            if let years = career.market?.transactionYears {
                let past: (Int) -> Bool = shape.map { kept in
                    { kept.transactions[$0] != nil || kept.filedTransactions?[$0] != nil }
                } ?? { $0 < cutoff }
                if let removed = career.market?.removeTransactionYears(Set(years.filter(past))) {
                    vault.transactions = removed.inline
                    vault.filedTransactions = removed.filed.isEmpty ? nil : removed.filed
                }
            }
            let medical = career.medicalArchive.filed
            vault.filedMedical = medical.isEmpty ? nil : medical
            career.medicalArchive.filed = [:]
            if let reports = career.medicalArchive.live {
                var live: [Int: [InjuryRecord]] = [:]
                for (id, records) in reports {
                    // Medical follow-ups only change a report that is still open, so open reports stay live.
                    let moved = count(records, kept: shape.map { $0.injuries[id]?.count ?? 0 }) {
                        $0.year < cutoff && ($0.followUp == nil || $0.followUp?.clearance != nil)
                    }
                    if moved > 0 { vault.injuries[id] = Array(records.prefix(moved)) }
                    if moved < records.count || records.isEmpty { live[id] = Array(records.dropFirst(moved)) }
                }
                career.medicalArchive.live = live
            }
            if let retired = career.retirees {
                let moved = count(retired, kept: shape?.retirees.count) { $0.year < cutoff }
                vault.retirees = Array(retired.prefix(moved))
                career.retirees = Array(retired.dropFirst(moved))
            }
            var prospects = career.prospectArchive
            if !prospects.filed.isEmpty {
                vault.filedDraftClasses = prospects.filed
                prospects.filed = [:]
            }
            if let drafted = prospects.live {
                let past: (Int, Prospect) -> Bool = shape.map { kept in { id, _ in kept.draftClasses[id] != nil } } ?? { _, prospect in
                    (prospect.collegeClassYear ?? prospect.selectionProjection?.year).map { $0 < cutoff } ?? false
                }
                vault.draftClasses = drafted.filter { past($0.key, $0.value) }
                prospects.live = drafted.filter { !past($0.key, $0.value) }
            }
            career.prospectArchive = prospects
            return vault
        }

        private func protectedProspectIDs(in career: Career) -> Set<Int> {
            Set(career.currentPersonnel().keys).union((career.market?.contracts ?? [:]).keys)
        }

        func hasFileableProspects(in career: Career) -> Bool {
            guard !draftClasses.isEmpty else { return false }
            let protected = protectedProspectIDs(in: career)
            return draftClasses.contains { id, file in file.id == id && !protected.contains(id) }
        }

        func filingProspects(in career: Career, encoder: PropertyListEncoder) throws -> SeasonVault {
            guard !draftClasses.isEmpty || filedDraftClasses != nil else { return self }
            let protected = protectedProspectIDs(in: career)
            var stored = self
            var files = filedDraftClasses ?? [:]
            for id in files.keys where protected.contains(id) {
                guard let file = files.removeValue(forKey: id) else { continue }
                stored.draftClasses[id] = try file.read(player: id)
            }
            for (id, file) in draftClasses where file.id == id && !protected.contains(id) {
                files[id] = try FiledDraftProspect(file, using: encoder)
                stored.draftClasses[id] = nil
            }
            stored.filedDraftClasses = files.isEmpty ? nil : files
            return stored
        }

        func validateProspects(filed: Bool) throws {
            guard filed == (filedDraftClasses != nil) else { throw CocoaError(.fileReadCorruptFile) }
            guard let files = filedDraftClasses else { return }
            guard !files.isEmpty, files.keys.allSatisfy({ draftClasses[$0] == nil }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            for (id, file) in files { try file.validate(player: id) }
        }

        func filingTransactions() throws -> SeasonVault {
            guard !transactions.isEmpty else { return self }
            var stored = self
            var files = filedTransactions ?? [:]
            for (year, entries) in transactions {
                files[year] = try FiledTransactionYear(entries)
            }
            stored.filedTransactions = files
            stored.transactions = [:]
            return stored
        }

        func medicalPlayers(in career: Career) -> Set<Int> {
            guard !injuries.isEmpty else { return [] }
            let retirees = Set((career.retirees ?? []).lazy.map(\.id).filter { injuries[$0] != nil })
            guard !retirees.isEmpty else { return [] }
            return retirees.subtracting(career.currentPersonnel().keys)
        }

        func filingMedical(in career: Career) throws -> SeasonVault {
            let players = medicalPlayers(in: career)
            var stored = self
            var pages = stored.filedMedical ?? [:]
            // A save can return a formerly retired player to the active pool. Keep any
            // new completed reports in order with that player's earlier filed history.
            for player in stored.injuries.keys where !players.contains(player) {
                if let page = pages.removeValue(forKey: player) {
                    stored.injuries[player] = try page.read() + (stored.injuries[player] ?? [])
                }
            }
            for player in players {
                guard let records = stored.injuries.removeValue(forKey: player) else { continue }
                let prior = try pages[player]?.read() ?? []
                pages[player] = try FiledMedicalReports(prior + records)
            }
            stored.filedMedical = pages.isEmpty ? nil : pages
            return stored
        }

        func validateMedical(filed: Bool) throws {
            guard filed == (filedMedical != nil) else { throw CocoaError(.fileReadCorruptFile) }
            guard let filedMedical else { return }
            guard !filedMedical.isEmpty, filedMedical.keys.allSatisfy({ injuries[$0] == nil }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            for page in filedMedical.values { try page.validate() }
        }

        func validateTransactions(filed: Bool) throws {
            guard filed == (filedTransactions != nil) else { throw CocoaError(.fileReadCorruptFile) }
            guard let filedTransactions else { return }
            guard transactions.isEmpty, !filedTransactions.isEmpty,
                  filedTransactions.keys.allSatisfy({ $0 < cutoff }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            for page in filedTransactions.values { try page.validate() }
        }

        func openingFilm(filed: Bool) throws -> SeasonVault {
            guard filed == (filedFilm != nil) else { throw CocoaError(.fileReadCorruptFile) }
            guard let filedFilm else { return self }
            guard film.isEmpty, !filedFilm.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            var opened = self
            opened.film = try filedFilm.map { try $0.reopen() }
            opened.filedFilm = nil
            return opened
        }

        func restore(into career: inout Career) throws {
            if !film.isEmpty { career.filmArchive = film + (career.filmArchive ?? []) }
            if !playoffBooks.isEmpty { career.otherPlayoffBooks = playoffBooks + (career.otherPlayoffBooks ?? []) }
            if !leagueGames.isEmpty {
                career.leagueGameSeasons = (career.leagueGameSeasons ?? [:]).merging(leagueGames) { live, _ in live }
            }
            let transactionFiles = filedTransactions ?? [:]
            if !transactions.isEmpty || !transactionFiles.isEmpty {
                guard career.market != nil else { throw CocoaError(.fileReadCorruptFile) }
                career.market?.restoreTransactionYears(transactions, filed: transactionFiles)
            }
            if !injuries.isEmpty {
                var reports = career.medicalArchive.live ?? [:]
                for (id, records) in injuries { reports[id] = records + (reports[id] ?? []) }
                career.medicalArchive.live = reports
            }
            career.medicalArchive.filed = filedMedical ?? [:]
            if !retirees.isEmpty { career.retirees = retirees + (career.retirees ?? []) }
            var prospects = career.prospectArchive
            if !draftClasses.isEmpty {
                prospects.live = (prospects.live ?? [:]).merging(draftClasses) { kept, _ in kept }
            }
            if let files = filedDraftClasses {
                guard files.keys.allSatisfy({ prospects.live?[$0] == nil }) else { throw CocoaError(.fileReadCorruptFile) }
                prospects.filed = files
            }
            career.prospectArchive = prospects
        }
    }

    #if canImport(CryptoKit)
    private struct ExportCheckpoint {
        let id: UUID
        let signature: PrimarySignature
        let title: String
    }
    #endif

    private final class Session {
        let lock = NSLock()
        var id: UUID?
        var validSignature: PrimarySignature?
        var history: HistoryCache?

        #if canImport(CryptoKit)
        // Keep only one checkpoint's digest and title when the iPhone returns to the shelf.
        var exportCheckpoint: ExportCheckpoint?
        #endif

        func clear() {
            id = nil
            validSignature = nil
            history = nil
        }
    }

    public let directory: URL
    private let session = Session()
    public init(directory: URL) { self.directory = directory }

    public func ids() throws -> [UUID] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return [] }
        let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        let saves = files.filter { ["career", "backup"].contains($0.pathExtension) }
        var modified: [UUID: Date] = [:]
        for file in saves {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { continue }
            let date = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast
            modified[id] = max(modified[id] ?? .distantPast, date)
        }
        return modified.keys.sorted { modified[$0] == modified[$1] ? $0.uuidString < $1.uuidString : modified[$0]! > modified[$1]! }
    }

    /// Display data for the iPhone's saved-career shelf. A regular save writes it with the checkpoint label.
    public struct ShelfOverview: Codable, Equatable, Sendable {
        public let club: Int?
        public let name, checkpoint, settings: String
        public let record, spokenRecord: String?

        public var title: String { "\(name) · \(checkpoint)" }
        public var spoken: String { [title, spokenRecord, settings].compactMap { $0 }.joined(separator: ", ") }

        fileprivate init(_ career: Career) {
            club = career.userClub
            settings = career.effectiveSettings.label
            let phase = career.staffOffice?.retired == true ? "Retired" : career.calendarPeriod
            checkpoint = "\(career.personnelYear) · \(phase)"
            if let club, career.clubs.indices.contains(club) {
                name = career.clubs[club].name
                let standings = Standings.table(career.schedule)[club]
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

    private struct SaveSummary: Codable {
        let id: UUID
        let label: String
        let size: Int
        let modified: Date
        var usesPersonnelYear: Bool?
        var settings: CareerSettings?
        var overview: ShelfOverview?
    }

    private func matchingSummary(for id: UUID) -> SaveSummary? {
        let values = try? url(id, "career").resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        guard let data = try? Data(contentsOf: url(id, "summary")),
              let cached = try? PropertyListDecoder().decode(SaveSummary.self, from: data),
              cached.id == id, cached.size == values?.fileSize, cached.modified == values?.contentModificationDate else { return nil }
        return cached
    }

    public func shelfOverview(for id: UUID) throws -> ShelfOverview {
        try session.lock.withLock {
            if let overview = matchingSummary(for: id)?.overview { return overview }
            let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
            let before = try? url(id, "career").resourceValues(forKeys: keys)
            let saved = try snapshot(id)
            let overview = ShelfOverview(saved.career)
            // Older saves earn a cache entry after a validated read. If the primary changed
            // during the read, or the shelf had to use the backup, leave the cache alone.
            if !saved.fromBackup, let before, let date = before.contentModificationDate,
               before.fileSize == saved.data.count,
               let after = try? url(id, "career").resourceValues(forKeys: keys),
               after.fileSize == before.fileSize, after.contentModificationDate == date {
                writeSummary(overview, for: saved.career, size: saved.data.count, modified: date)
            }
            return overview
        }
    }

    public func label(for id: UUID) throws -> String {
        try shelfEntry(for: id).title
    }

    public func shelfEntry(for id: UUID) throws -> (title: String, settings: CareerSettings) {
        if let cached = matchingSummary(for: id) {
            if cached.usesPersonnelYear != true {
                let fields = cached.label.components(separatedBy: " · ")
                if fields.count == 3, let year = Int(fields[1]), LeaguePhase(rawValue: fields[2])?.preparesNextSeason == true {
                    return ("\(fields[0]) · \(year + 1) · \(fields[2])", cached.settings ?? CareerSettings())
                }
            }
            return (cached.label, cached.settings ?? CareerSettings())
        }
        let career = try load(id)
        return (title(career), career.effectiveSettings)
    }

    private func title(_ game: Career) -> String {
        let club = game.userClub.map { game.clubs[$0].name } ?? "Job interviews"
        let phase = game.staffOffice?.retired == true ? "Retired" : game.calendarPeriod
        return "\(club) · \(game.personnelYear) · \(phase)"
    }

    public func load(_ id: UUID) throws -> Career {
        try resume(id).career
    }

    private struct Snapshot {
        let career: Career
        let history: HistoryCache?
        let data: Data
        let fromBackup: Bool
        let savedAt: Date?
    }

    private func snapshot(_ id: UUID, matchingFile: Snapshot? = nil, primaryData: Data? = nil) throws -> Snapshot {
        func read(_ suffix: String) throws -> Snapshot {
            let data: Data
            if suffix == "career", let primaryData {
                data = primaryData
            } else {
                data = try Data(contentsOf: url(id, suffix))
            }
            if let matchingFile, matchingFile.career.id == id, matchingFile.data == data {
                return Snapshot(career: matchingFile.career, history: matchingFile.history, data: data,
                                fromBackup: suffix == "backup", savedAt: matchingFile.savedAt)
            }
            let result = try decode(data, expectedID: id)
            return Snapshot(career: result.career, history: result.history, data: data, fromBackup: suffix == "backup", savedAt: result.savedAt)
        }
        do { return try read("career") }
        catch let error as FormatError { throw error }
        catch { return try read("backup") }
    }

    /// Release the decoded history and validation bytes when the player leaves a career.
    public func closeSession() {
        session.lock.withLock { session.clear() }
    }

    /// Removes a saved career from this device for good: its save, backup, shelf summary and anything else filed
    /// under its id (#537). Other careers are untouched.
    public func delete(_ id: UUID) throws {
        session.lock.withLock { if session.id == id { session.clear() } }
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return }
        for file in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        where file.deletingPathExtension().lastPathComponent == id.uuidString {
            try manager.removeItem(at: file)
        }
    }

    public func resume(_ id: UUID) throws -> (career: Career, notice: String?) {
        try session.lock.withLock {
            if session.id != id { session.clear() }
            let saved = try snapshot(id)
            session.id = id
            session.validSignature = saved.fromBackup ? nil : Self.primarySignature(of: saved.data)
            session.history = saved.history
            #if canImport(CryptoKit)
            if let signature = session.validSignature {
                session.exportCheckpoint = ExportCheckpoint(id: id, signature: signature, title: title(saved.career))
            }
            #endif
            let notice = saved.fromBackup ? "Resumed the previous save. \(title(saved.career))." : nil
            return (saved.career, notice)
        }
    }

    public func export(_ id: UUID) throws -> (data: Data, title: String, fromBackup: Bool) {
        try session.lock.withLock {
            var primaryData: Data?
            #if canImport(CryptoKit)
            if let checkpoint = session.exportCheckpoint, checkpoint.id == id,
               let primary = try? Data(contentsOf: url(id, "career")) {
                // The validated content must match the same bytes that will be shared.
                if Self.primarySignature(of: primary) == checkpoint.signature {
                    return (primary, checkpoint.title, false)
                }
                primaryData = primary
            }
            #endif
            let saved = try snapshot(id, primaryData: primaryData)
            let label = title(saved.career)
            #if canImport(CryptoKit)
            if !saved.fromBackup {
                session.exportCheckpoint = ExportCheckpoint(id: id, signature: Self.primarySignature(of: saved.data),
                                                            title: label)
            }
            #endif
            return (saved.data, label, saved.fromBackup)
        }
    }

    public struct Import {
        public let title: String
        public let existingTitle: String?
        public let matchesLocal: Bool
        public var replacesLocal: Bool { existingTitle != nil && !matchesLocal }
        public var prompt: String {
            if matchesLocal { return "Career already saved" }
            return replacesLocal ? "Replace local career?" : "Import career?"
        }
        public var action: String {
            if matchesLocal { return "Open saved career" }
            return replacesLocal ? "Replace and open" : "Import and open"
        }
        fileprivate let career: Career
        fileprivate let data: Data
        fileprivate let history: HistoryCache?
        fileprivate let previous: Data?
        fileprivate let previousWasPrimary: Bool
    }

    private func localCopy(_ id: UUID, matchingFile: Snapshot? = nil) throws -> Snapshot? {
        guard ["career", "backup"].contains(where: { FileManager.default.fileExists(atPath: url(id, $0).path) }) else { return nil }
        return try snapshot(id, matchingFile: matchingFile)
    }

    public func previewImport(_ data: Data) throws -> Import {
        let validated: Snapshot
        do {
            let decoded = try decode(data, expectedID: nil)
            validated = Snapshot(career: decoded.career, history: decoded.history, data: data,
                                 fromBackup: false, savedAt: decoded.savedAt)
        }
        catch let error as FormatError { throw error }
        catch { throw TransferError.invalidFile }
        return try session.lock.withLock {
            // The incoming file has already been decoded. Either identical local copy needs only a byte comparison.
            let incoming = validated.career
            let existing = try localCopy(incoming.id, matchingFile: validated)
            let matches = existing.map { !$0.fromBackup && $0.data == data } ?? false
            var incomingTitle = title(incoming)
            var localTitle = existing.map { title($0.career) }
            if !matches, let existing, incomingTitle == localTitle {
                let formatter = DateFormatter()
                formatter.dateStyle = .short
                formatter.timeStyle = .medium
                func checkpoint(_ stamp: Date?) -> String { stamp.map { formatter.string(from: $0) } ?? "Save time unavailable" }
                incomingTitle += " · \(checkpoint(validated.savedAt))"
                localTitle = "\(title(existing.career)) · \(checkpoint(existing.savedAt))"
            }
            return Import(title: incomingTitle, existingTitle: localTitle, matchesLocal: matches,
                          career: incoming, data: data, history: validated.history,
                          previous: existing?.data, previousWasPrimary: existing?.fromBackup == false)
        }
    }

    public func install(_ incoming: Import, replacing: Bool = false) throws -> Career {
        let installOnDisk = { () throws -> Career in
            let prior: Data?
            let priorIsPrimary: Bool
            if incoming.previousWasPrimary, let previous = incoming.previous,
               (try? Data(contentsOf: url(incoming.career.id, "career"))) == previous {
                prior = previous
                priorIsPrimary = true
            } else {
                let validated = Snapshot(career: incoming.career, history: incoming.history, data: incoming.data,
                                         fromBackup: false, savedAt: nil)
                let local = try localCopy(incoming.career.id, matchingFile: validated)
                prior = local?.data
                priorIsPrimary = local?.fromBackup == false
            }
            guard prior == incoming.previous else { throw TransferError.changed }
            if prior == incoming.data, priorIsPrimary {
                session.id = incoming.career.id
                session.validSignature = Self.primarySignature(of: incoming.data)
                return incoming.career
            }
            guard prior == nil || replacing else { throw TransferError.confirmReplacement }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try write(incoming.data, career: incoming.career, history: nil, confirmedPrimary: priorIsPrimary ? prior : nil)
            return incoming.career
        }
        return try session.lock.withLock {
            let installed = try installOnDisk()
            session.history = incoming.history
            return installed
        }
    }

    private enum TransferError: LocalizedError {
        case invalidFile, changed, confirmReplacement
        var errorDescription: String? {
            switch self {
            case .invalidFile: return "Choose a readable Sunday Personnel career file."
            case .changed: return "The local career changed. Open the file again to compare the two saves."
            case .confirmReplacement: return "Confirm which copy of this career to keep."
            }
        }
    }

    public func save(_ career: Career) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try session.lock.withLock {
            var history: HistoryCache?
            let envelope: Envelope
            let cached = session.id == career.id ? session.history : nil
            var packed = career
            let legacyRows = packed.fileRetiredPlayerHistories { player, rows in
                guard let cached, cached.legacyRetiredRows[player] == rows else { return nil }
                return cached.retired[player]
            }
            let playerArchive = packed.historyArchive
            var live = packed
            live.playerHistory = nil
            let unsplit = live
            var vault = SeasonVault.split(&live, like: cached?.vault)
            var vaultPayload: VaultPayload?
            var vaultTransactionsAreFiled = false
            var vaultMedicalIsFiled = false
            var vaultProspectsAreFiled = false
            var vaultLeagueGameFormat = LeagueGameVaultFormat.legacy
            if let cached, let payload = cached.vaultPayload, cached.vault == vault,
               !cached.vaultFilmIsFiled,
               cached.vaultTransactionsAreFiled || vault.transactions.isEmpty,
               cached.vaultMedicalIsFiled || vault.medicalPlayers(in: packed).isEmpty,
               cached.vaultProspectsAreFiled || !vault.hasFileableProspects(in: packed) {
                vaultPayload = payload
                vaultTransactionsAreFiled = cached.vaultTransactionsAreFiled
                vaultMedicalIsFiled = cached.vaultMedicalIsFiled
                vaultProspectsAreFiled = cached.vaultProspectsAreFiled
                vaultLeagueGameFormat = cached.vaultLeagueGameFormat
            } else {
                live = unsplit
                vault = SeasonVault.split(&live)
            }
            if let records = playerArchive.active, playerArchive.count >= 2_000 || !vault.isEmpty || !playerArchive.filed.isEmpty {
                let archived: HistoryCache
                if let cached, cached.records == records {
                    archived = cached
                } else {
                    var groups = Array(repeating: PlayerHistory(), count: 4)
                    for (id, seasons) in records { groups[id & 3][id] = seasons }
                    let pages = try groups.map { CareerArchivePage.storing(try encoder.encode($0)) }
                    archived = HistoryCache(records: records, pages: pages)
                }
                if vaultPayload == nil, !vault.isEmpty {
                    var stored = try vault.filingTransactions().filingMedical(in: packed)
                        .filingProspects(in: packed, encoder: encoder)
                    let indexedCache = cached?.vaultLeagueGameFormat == .indexed ? cached : nil
                    // A valid old archive can stay in place. File a limited number of seasons only when rebuilding.
                    stored.leagueGames = ArchivedLeagueGames.filingCounts(
                        in: stored.leagueGames, matching: indexedCache?.vault?.leagueGames ?? [:], limit: 2
                    ) {
                        // The cache already holds the indexed vault bytes. Read only its game pages on a rebuild.
                        guard let payload = indexedCache?.vaultPayload,
                              let decoded = try? PropertyListDecoder().decode(FiledLeagueGamePages.self, from: payload.read()) else {
                            return [:]
                        }
                        return decoded.leagueGames
                    }
                    vaultTransactionsAreFiled = stored.filedTransactions != nil
                    vaultMedicalIsFiled = stored.filedMedical != nil
                    vaultProspectsAreFiled = stored.filedDraftClasses != nil
                    vaultLeagueGameFormat = stored.hasIndexedGameLogs ? .indexed : .legacy
                    vaultPayload = VaultPayload(try encoder.encode(stored))
                }
                let retired = playerArchive.filed
                var retiredPage: RetiredHistoryPage?
                if !retired.isEmpty {
                    if let cached, cached.retired == retired, let page = cached.retiredPage {
                        retiredPage = page
                    } else {
                        retiredPage = try RetiredHistoryPage(retired, encoder: encoder)
                    }
                }
                let expandedPages = Dictionary(uniqueKeysWithValues: archived.pages.enumerated().compactMap { index, page in
                    page.expandedSize.map { (index, $0) }
                })
                var filedSignings: [Int: SigningReportPage]?
                if var signings = live.market?.signingHistory,
                   signings.live?.isEmpty == false || !signings.filed.isEmpty {
                    let personnel = Set(packed.currentPersonnel().keys)
                    try signings.file(before: packed.year - 1, keeping: personnel, encoder: encoder)
                    filedSignings = signings.filed.isEmpty ? nil : signings.filed
                    signings.filed = [:]
                    live.market?.signingHistory = signings
                }
                let dynasty = Dynasty(live: try encoder.encode(live), pages: archived.pages.map(\.bytes), players: playerArchive.count,
                                      vault: vaultPayload?.page?.bytes, retiredHistory: retiredPage,
                                      expandedPages: expandedPages.isEmpty ? nil : expandedPages,
                                      expandedVault: vaultPayload?.page?.expandedSize, vaultBlocks: vaultPayload?.chunks,
                                      filedSignings: filedSignings)
                let rawVersion = retiredPage == nil ? (vaultPayload == nil ? 2 : 3) : 4
                let version = filedSignings != nil ? 12 : vaultProspectsAreFiled ? 11 : dynasty.vaultBlocks != nil ? 10 : vaultLeagueGameFormat == .indexed ? 9
                    : vaultMedicalIsFiled ? 8 : vaultTransactionsAreFiled ? 7 : (dynasty.hasCompressedArchives ? 5 : rawVersion)
                envelope = Envelope(version: version, dynasty: dynasty)
                history = HistoryCache(records: records, pages: archived.pages, vault: vaultPayload == nil ? nil : vault,
                                       vaultPayload: vaultPayload, vaultTransactionsAreFiled: vaultTransactionsAreFiled,
                                       vaultMedicalIsFiled: vaultMedicalIsFiled, vaultProspectsAreFiled: vaultProspectsAreFiled,
                                       vaultLeagueGameFormat: vaultLeagueGameFormat,
                                       retired: retired, retiredPage: retiredPage, legacyRetiredRows: legacyRows)
            } else {
                envelope = Envelope(version: 1, career: career)
            }
            let data = try encoder.encode(envelope)
            try write(data, career: career, history: history)
        }
    }

    // Called under the session lock by both autosave and a confirmed import.
    private func write(_ data: Data, career: Career, history: HistoryCache?, confirmedPrimary: Data? = nil) throws {
        let current = url(career.id, "career")
        let prior: Data?
        do { prior = try Data(contentsOf: current) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { prior = nil }
        if let confirmedPrimary, prior != confirmedPrimary { throw TransferError.changed }
        if let prior {
            // A file that still matches its validated content can become the recovery copy without decoding it again.
            var valid = confirmedPrimary != nil || (session.id == career.id &&
                session.validSignature.map { $0 == Self.primarySignature(of: prior) } == true)
            if !valid {
                do { _ = try decode(prior, expectedID: career.id); valid = true }
                catch let error as FormatError { throw error }
                catch { /* Keep the existing backup when the primary is damaged. */ }
            }
            if valid {
                try prior.write(to: url(career.id, "backup"), options: .atomic)
            }
        }
        try data.write(to: current, options: .atomic)
        session.id = career.id
        let signature = Self.primarySignature(of: data)
        session.validSignature = signature
        session.history = history
        #if canImport(CryptoKit)
        session.exportCheckpoint = ExportCheckpoint(id: career.id, signature: signature, title: title(career))
        #endif
        if let values = try? current.resourceValues(forKeys: [.contentModificationDateKey]), let date = values.contentModificationDate {
            writeSummary(ShelfOverview(career), for: career, size: data.count, modified: date)
        }
    }

    private func writeSummary(_ overview: ShelfOverview, for career: Career, size: Int, modified: Date) {
        let summary = SaveSummary(id: career.id, label: overview.title, size: size, modified: modified,
                                  usesPersonnelYear: true, settings: career.creationSettings, overview: overview)
        if let cached = try? PropertyListEncoder().encode(summary) {
            try? cached.write(to: url(career.id, "summary"), options: .atomic)
        }
    }

    private enum FormatError: LocalizedError {
        case newerVersion
        var errorDescription: String? { "This career needs a newer version of Sunday Personnel. Update the game to resume it." }
    }

    private struct Envelope: Codable {
        var version: Int
        var career: Career?
        var dynasty: Dynasty?
        var savedAt: Date?

        init(version: Int, career: Career? = nil, dynasty: Dynasty? = nil) {
            self.version = version
            self.career = career
            self.dynasty = dynasty
            savedAt = Date()
        }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            version = try fields.decode(Int.self, forKey: .version)
            // Read the version before fields whose meaning may change in a later format.
            guard version <= 12 else { throw FormatError.newerVersion }
            career = try fields.decodeIfPresent(Career.self, forKey: .career)
            dynasty = try fields.decodeIfPresent(Dynasty.self, forKey: .dynasty)
            savedAt = try fields.decodeIfPresent(Date.self, forKey: .savedAt)
        }
    }

    private struct Dynasty: Codable {
        let live: Data
        let pages: [Data]
        let players: Int
        /// Version 3 and later: the encoded `SeasonVault`, when present.
        var vault: Data?
        /// Version 4 and later: the indexed player files for permanently retired players.
        var retiredHistory: RetiredHistoryPage?
        /// Version 5 specifies a decoded length for each LZ4 archive block.
        var expandedPages: [Int: Int]?
        var expandedVault: Int?
        /// Version 10 files a large vault as separately validated blocks.
        var vaultBlocks: SeasonVaultBlocks?
        /// Version 12 holds inactive signing reports outside the inline market.
        var filedSignings: [Int: SigningReportPage]?

        var hasCompressedArchives: Bool {
            expandedPages?.isEmpty == false || expandedVault != nil || retiredHistory?.expandedSize != nil
        }
    }

    private final class Restore: @unchecked Sendable {
        let lock = NSLock()
        var live: Career?
        var records: PlayerHistory = [:]
        var vault: SeasonVault?
        var vaultFilmIsFiled = false
        var retired: [Int: FiledPlayerSeasons] = [:]
        var failure: Error?
    }

    private func decode(_ data: Data, expectedID: UUID?) throws -> (career: Career, history: HistoryCache?, savedAt: Date?) {
        let envelope: Envelope
        if data.starts(with: Data("bplist00".utf8)) {
            envelope = try PropertyListDecoder().decode(Envelope.self, from: data)
        } else {
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        }
        var career: Career
        var history: HistoryCache?
        switch envelope.version {
        case 1:
            guard let live = envelope.career, envelope.dynasty == nil,
                  live.leagueGameSeasons?.values.contains(where: \.hasIndexedCounts) != true else {
                throw CocoaError(.fileReadCorruptFile)
            }
            career = live
        case 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12:
            guard let dynasty = envelope.dynasty, envelope.career == nil, dynasty.pages.count == 4 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let sizes = dynasty.expandedPages ?? [:]
            let uncompressed = envelope.version < 5
            let filmIsRequired = envelope.version == 6
            let transactionsAreRequired = envelope.version == 7
            let medicalIsRequired = envelope.version == 8
            let indexedGameLogsAreRequired = envelope.version == 9
            let vaultBlocksAreRequired = envelope.version == 10
            let prospectFilesAreRequired = envelope.version == 11
            let signingReportsAreRequired = envelope.version == 12
            let vaultBlocksAreSupported = vaultBlocksAreRequired || prospectFilesAreRequired || signingReportsAreRequired
            let indexedGameLogsAreSupported = indexedGameLogsAreRequired || vaultBlocksAreSupported
            let filedVault = filmIsRequired || transactionsAreRequired || medicalIsRequired || indexedGameLogsAreSupported
            guard (dynasty.hasCompressedArchives || filedVault) == !uncompressed,
                  signingReportsAreRequired == (dynasty.filedSignings != nil),
                  !vaultBlocksAreRequired || dynasty.vaultBlocks != nil,
                  dynasty.vaultBlocks == nil || (vaultBlocksAreSupported && dynasty.vault == nil),
                  !filedVault || signingReportsAreRequired || dynasty.vault != nil || dynasty.vaultBlocks != nil,
                  sizes.keys.allSatisfy(dynasty.pages.indices.contains),
                  dynasty.expandedVault == nil || dynasty.vault != nil,
                  envelope.version != 2 || dynasty.vault == nil,
                  envelope.version != 3 || dynasty.vault != nil,
                  !uncompressed || (dynasty.retiredHistory != nil) == (envelope.version == 4) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let pages = dynasty.pages.enumerated().map { index, bytes in CareerArchivePage(bytes, expandedSize: sizes[index]) }
            let vaultPayload = dynasty.vaultBlocks.map(VaultPayload.blocks) ?? dynasty.vault.map {
                VaultPayload.page(CareerArchivePage($0, expandedSize: dynasty.expandedVault))
            }
            let restored = Restore()
            DispatchQueue.concurrentPerform(iterations: dynasty.pages.count + 3) { index in
                do {
                    let decoder = PropertyListDecoder()
                    if index == dynasty.pages.count + 2 {
                        guard let page = dynasty.retiredHistory else { return }
                        let retired = try page.read(with: decoder)
                        restored.lock.withLock { restored.retired = retired }
                    } else if index == dynasty.pages.count + 1 {
                        guard let payload = vaultPayload else { return }
                        let stored = try decoder.decode(SeasonVault.self, from: payload.read())
                        guard (!indexedGameLogsAreRequired || stored.hasIndexedGameLogs),
                              indexedGameLogsAreSupported || !stored.hasIndexedGameLogs else {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                        let transactionsAreFiled = transactionsAreRequired
                            || ((medicalIsRequired || indexedGameLogsAreSupported) && stored.filedTransactions != nil)
                        let medicalIsFiled = medicalIsRequired || (indexedGameLogsAreSupported && stored.filedMedical != nil)
                        try stored.validateTransactions(filed: transactionsAreFiled)
                        try stored.validateMedical(filed: medicalIsFiled)
                        try stored.validateProspects(filed: prospectFilesAreRequired ||
                            (signingReportsAreRequired && stored.filedDraftClasses != nil))
                        let filmIsFiled = filmIsRequired || (filedVault && stored.filedFilm != nil)
                        let vault = try stored.openingFilm(filed: filmIsFiled)
                        restored.lock.withLock {
                            restored.vault = vault
                            restored.vaultFilmIsFiled = filmIsFiled
                        }
                    } else if index == dynasty.pages.count {
                        let live = try decoder.decode(Career.self, from: dynasty.live)
                        guard live.playerHistory == nil,
                              live.leagueGameSeasons?.values.contains(where: \.hasIndexedCounts) != true else {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                        restored.lock.withLock { restored.live = live }
                    } else {
                        let page = try decoder.decode(PlayerHistory.self, from: pages[index].read())
                        guard page.keys.allSatisfy({ ($0 & 3) == index }) else { throw CocoaError(.fileReadCorruptFile) }
                        restored.lock.withLock { restored.records.merge(page) { existing, _ in existing } }
                    }
                } catch { restored.lock.withLock { restored.failure = error } }
            }
            if let failure = restored.failure { throw failure }
            guard let live = restored.live, restored.records.count + restored.retired.count == dynasty.players,
                  restored.retired.keys.allSatisfy({ restored.records[$0] == nil }) else { throw CocoaError(.fileReadCorruptFile) }
            career = live
            career.historyArchive.active = restored.records
            career.historyArchive.filed = restored.retired
            try restored.vault?.restore(into: &career)
            if let pages = dynasty.filedSignings {
                guard !pages.isEmpty, var signings = career.market?.signingHistory else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                for (bucket, page) in pages { try page.validate(bucket: bucket, inline: signings.live) }
                signings.filed = pages
                career.market?.signingHistory = signings
            }
            history = HistoryCache(records: restored.records, pages: pages, vault: restored.vault,
                                   vaultPayload: vaultPayload,
                                   vaultFilmIsFiled: restored.vaultFilmIsFiled,
                                   vaultTransactionsAreFiled: restored.vault?.filedTransactions != nil,
                                   vaultMedicalIsFiled: restored.vault?.filedMedical != nil,
                                   vaultProspectsAreFiled: restored.vault?.filedDraftClasses != nil,
                                   vaultLeagueGameFormat: restored.vault?.hasIndexedGameLogs == true ? .indexed : .legacy,
                                   retired: restored.retired, retiredPage: dynasty.retiredHistory)
        default: throw CocoaError(.fileReadCorruptFile)
        }
        let indices = career.clubs.indices
        guard expectedID == nil || career.id == expectedID, career.clubs.count == Career.names.count,
              career.offices.count == indices.count, indices.allSatisfy({ career.clubs[$0].id == $0 && career.offices[$0].id == $0 }),
              career.userClub.map(indices.contains) != false, career.openings.allSatisfy(indices.contains),
              career.schedule.allSatisfy({ indices.contains($0.home) && indices.contains($0.away) }),
              career.year > 0, career.year < Int.max - 4 else { throw CocoaError(.fileReadCorruptFile) }
        career.prepareManagement()
        // Capture the old roster before the first trade or hire can change its teaching history.
        if career.week > 1 && career.seasonInstruction == nil { career.prepareSeasonInstruction() }
        career.restoreStaffRecords()
        career.restoreCoordinatorNickelLeans()
        career.restoreActiveLinebackerTape()
        career.restorePublicDraftBoard()
        career.restoreScoutingOffice()
        career.restoreLatestFixture()
        career.restoreLatestFinalChance()
        career.restoreCampFieldGoals()
        career.restoreActivePayroll()
        career.restoreInjuredDepthOrder()
        career.restoreUnsignedSpringMarket()
        career.restoreSpringRetirementDate()
        return (career, history, envelope.savedAt)
    }

    private func url(_ id: UUID, _ suffix: String) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension(suffix)
    }
}
