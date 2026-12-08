import Foundation

/// A prototype section with legacy player files and separately encoded, reusable compact batches.
struct BoundedRetiredHistory {
    typealias Entries = IndexedRetiredHistory.Entries

    private struct StoredPage: Codable, Equatable {
        let payload: Data
        let expandedSize: Int?
        let checksum: UInt64

        init(_ raw: Data) {
            let page = CareerArchivePage.storing(raw, trimBackingStorage: true)
            payload = page.bytes
            expandedSize = page.expandedSize
            checksum = CareerArchivePage.checksum(of: payload)
        }

        func read() throws -> Data {
            guard CareerArchivePage.checksum(of: payload) == checksum else { throw CocoaError(.fileReadCorruptFile) }
            return try CareerArchivePage(payload, expandedSize: expandedSize).read()
        }
    }

    private struct Section: Codable {
        let remaining: StoredPage?
        let compact: [StoredPage]
    }

    private var legacy: Entries
    private var storedBatches: [StoredPage] = []
    private var indexes: [IndexedRetiredHistory] = []
    private var batchForPlayer: [String: Int] = [:]

    var remainingCount: Int { legacy.count }
    var count: Int { remainingCount + batchForPlayer.count }
    var compactPayloads: [Data] { storedBatches.map(\.payload) }

    init(legacy: Entries) {
        self.legacy = legacy
    }

    init(encoded: Data) throws {
        let section = try PropertyListDecoder().decode(Section.self, from: encoded)
        if let remaining = section.remaining {
            let bytes = try remaining.read()
            guard let rows = try PropertyListSerialization.propertyList(from: bytes, format: nil) as? Entries else {
                throw CocoaError(.fileReadCorruptFile)
            }
            legacy = rows
        } else {
            legacy = [:]
        }
        for page in section.compact {
            let indexed = try IndexedRetiredHistory(page.read())
            guard indexed.playerIDs.allSatisfy({ legacy[$0] == nil && batchForPlayer[$0] == nil }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            append(page, indexed: indexed)
        }
    }

    /// Bound the new work by both the number of files and the length of their original season bytes.
    /// Files that cannot fit the budget stay available through the legacy reader.
    mutating func migrate(playerLimit: Int, sourceByteLimit: Int) throws -> (players: Int, sourceBytes: Int) {
        guard playerLimit > 0, sourceByteLimit > 0 else { return (0, 0) }
        var selected: Entries = [:]
        var sourceBytes = 0
        for id in legacy.keys.sorted() {
            guard let entry = legacy[id], let data = entry["data"] as? Data, !data.isEmpty else {
                throw CocoaError(.fileReadCorruptFile)
            }
            if data.count > sourceByteLimit - sourceBytes { continue }
            selected[id] = entry
            sourceBytes += data.count
            if selected.count == playerLimit || sourceBytes == sourceByteLimit { break }
        }
        guard !selected.isEmpty else { return (0, 0) }
        let raw = try IndexedRetiredHistory.encode(selected)
        let indexed = try IndexedRetiredHistory(raw)
        guard Set(indexed.playerIDs) == Set(selected.keys),
              indexed.playerIDs.allSatisfy({ batchForPlayer[$0] == nil }) else { throw CocoaError(.fileReadCorruptFile) }
        let page = StoredPage(raw)
        // Only the new batch is encoded. The old payloads remain immutable.
        for id in selected.keys { legacy[id] = nil }
        append(page, indexed: indexed)
        return (selected.count, sourceBytes)
    }

    func encoded() throws -> Data {
        let remainder = legacy.isEmpty ? nil : StoredPage(try IndexedRetiredHistory.plist(legacy))
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(Section(remaining: remainder, compact: storedBatches))
    }

    func decodeRows<T: Decodable>(_ type: T.Type, for id: String) throws -> T {
        if let batch = batchForPlayer[id] {
            return try indexes[batch].decodeRows(type, for: id)
        }
        guard let data = legacy[id]?["data"] as? Data else { throw CocoaError(.fileReadCorruptFile) }
        return try PropertyListDecoder().decode(type, from: data)
    }

    func restoredEntry(for id: String) throws -> [String: Any] {
        if let batch = batchForPlayer[id] { return try indexes[batch].restoredEntry(for: id) }
        guard let entry = legacy[id] else { throw CocoaError(.fileReadCorruptFile) }
        return entry
    }

    private mutating func append(_ page: StoredPage, indexed: IndexedRetiredHistory) {
        for id in indexed.playerIDs { batchForPlayer[id] = indexes.count }
        indexes.append(indexed)
        storedBatches.append(page)
    }
}
