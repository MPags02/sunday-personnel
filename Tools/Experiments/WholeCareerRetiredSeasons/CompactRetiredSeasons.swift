import Foundation

// This format number is reserved only inside the disposable benchmark build.
enum CompactRetiredSeasonTrial {
    static let version = 16
    static let playerLimit = 128
    static let byteLimit = 512 * 1_024
    static var writeCompact = false
}

/// One immutable batch shares its field table across the careers it contains.
final class CompactRetiredSeasonIndex {
    private let index: IndexedRetiredHistory

    init(_ index: IndexedRetiredHistory) { self.index = index }

    func history(_ id: String) throws -> [PlayerSeason] {
        try index.decodeRows([PlayerSeason].self, for: id)
    }

    func originalBytes(_ id: String) throws -> Data {
        guard let bytes = try index.restoredEntry(for: id)["data"] as? Data else { throw invalidHistory }
        return bytes
    }
}

private var invalidHistory: CocoaError { CocoaError(.fileReadCorruptFile) }

struct CompactRetiredSeasonBatch: Codable, Equatable {
    let ids: [Int]
    let bytes: Data
    let expandedSize: Int?
    let checksum: UInt64
    let sourceBytes: Int

    init(_ selected: [Int: FiledPlayerSeasons], sourceBytes: Int, encoder: PropertyListEncoder) throws {
        ids = selected.keys.sorted()
        self.sourceBytes = sourceBytes
        var original: IndexedRetiredHistory.Entries = [:]
        for id in ids {
            guard let file = selected[id],
                  let entry = try PropertyListSerialization.propertyList(from: encoder.encode(file), format: nil)
                    as? [String: Any] else { throw invalidHistory }
            original[String(id)] = entry
        }
        let page = CareerArchivePage.storing(try IndexedRetiredHistory.encode(original), trimBackingStorage: true)
        bytes = page.bytes
        expandedSize = page.expandedSize
        checksum = CareerArchivePage.checksum(of: bytes)
    }

    func read() throws -> [Int: FiledPlayerSeasons] {
        guard !ids.isEmpty, ids.count <= CompactRetiredSeasonTrial.playerLimit, ids == Set(ids).sorted(),
              sourceBytes > 0, sourceBytes <= CompactRetiredSeasonTrial.byteLimit,
              checksum == CareerArchivePage.checksum(of: bytes) else { throw invalidHistory }
        let page = CareerArchivePage(bytes, expandedSize: expandedSize)
        let index = try IndexedRetiredHistory(page.read())
        guard Set(index.playerIDs) == Set(ids.map { String($0) }) else { throw invalidHistory }
        let shared = CompactRetiredSeasonIndex(index)
        var files: [Int: FiledPlayerSeasons] = [:]
        for id in ids {
            let key = String(id)
            let metadata = try index.entryMetadata(for: key)
            guard let first = metadata["firstYear"] as? Int, let last = metadata["lastYear"] as? Int, first <= last,
                  metadata["lastName"] == nil || metadata["lastName"] is String else { throw invalidHistory }
            let position: Position?
            if let stored = metadata["lastNamedPosition"] {
                guard let label = stored as? String, let decoded = Position(rawValue: label) else { throw invalidHistory }
                position = decoded
            } else {
                position = nil
            }
            files[id] = FiledPlayerSeasons(index: shared, id: key, firstYear: first, lastYear: last,
                                           lastName: metadata["lastName"] as? String, lastNamedPosition: position)
        }
        return files
    }
}
