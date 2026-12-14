"""Hook a pinned compact codec into a disposable copy of the current save engine."""
from pathlib import Path
import sys

league, driver, index = map(Path, sys.argv[1:])


def patch(path, replacements):
    text = path.read_text()
    for old, new in replacements:
        assert text.count(old) == 1, (path.name, old)
        text = text.replace(old, new, 1)
    path.write_text(text)


patch(index, [
    ('    func restoredEntry(for id: String) throws -> [String: Any] {',
     '''    func entryMetadata(for id: String) throws -> [String: Any] {
        guard var entry = players[id], entry.removeValue(forKey: "data") is Data else { throw FormatError.invalidPage }
        return entry
    }

    func restoredEntry(for id: String) throws -> [String: Any] {'''),
])

patch(league / 'PlayerHistoryArchive.swift', [
    ('    private let page: CareerArchivePage',
     '''    private let page: CareerArchivePage?
    private let index: CompactRetiredSeasonIndex?
    private let indexID: String?'''),
    ('        self.firstYear = firstYear',
     '''        index = nil
        indexID = nil
        self.firstYear = firstYear'''),
    ('    init(from decoder: Decoder) throws {',
     '''    init(index: CompactRetiredSeasonIndex, id: String, firstYear: Int, lastYear: Int,
         lastName: String?, lastNamedPosition: Position?) {
        page = nil
        self.index = index
        indexID = id
        self.firstYear = firstYear
        self.lastYear = lastYear
        self.lastName = lastName
        self.lastNamedPosition = lastNamedPosition
    }

    init(from decoder: Decoder) throws {'''),
    ('        let data = try values.decode(Data.self, forKey: .data)',
     '''        index = nil
        indexID = nil
        let data = try values.decode(Data.self, forKey: .data)'''),
    ('        try values.encode(page.read(), forKey: .data)', '        try values.encode(originalBytes(), forKey: .data)'),
    ('''    func read() -> [PlayerSeason]? {
        try? PropertyListDecoder().decode([PlayerSeason].self, from: page.read())
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.page == rhs.page || lhs.read() == rhs.read()
    }''',
     '''    private func originalBytes() throws -> Data {
        if let page { return try page.read() }
        guard let index, let indexID else { throw CocoaError(.fileReadCorruptFile) }
        return try index.originalBytes(indexID)
    }

    var originalByteCount: Int? { page.map { $0.expandedSize ?? $0.bytes.count } }

    func read() -> [PlayerSeason]? {
        if let index, let indexID { return try? index.history(indexID) }
        return try? PropertyListDecoder().decode([PlayerSeason].self, from: originalBytes())
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        if let left = lhs.page, let right = rhs.page, left == right { return true }
        if let index = lhs.index, index === rhs.index, lhs.indexID == rhs.indexID { return true }
        return lhs.read() == rhs.read()
    }'''),
])

patch(league / 'CareerDisk.swift', [
    ('''        var expandedSize: Int?

        init(_ records: [Int: FiledPlayerSeasons], encoder: PropertyListEncoder) throws {
            let page = CareerArchivePage.storing(try encoder.encode(records))''',
     '''        var expandedSize: Int?
        var compactBatches: [CompactRetiredSeasonBatch]?

        init(_ records: [Int: FiledPlayerSeasons], cached: HistoryCache?, encoder: PropertyListEncoder) throws {
            var remaining = records
            var reusable: [CompactRetiredSeasonBatch] = []
            if let cached, let batches = cached.retiredPage?.compactBatches {
                for batch in batches where batch.ids.allSatisfy({ records[$0] != nil && cached.retired[$0] == records[$0] }) {
                    reusable.append(batch)
                    for id in batch.ids { remaining.removeValue(forKey: id) }
                }
            }
            if CompactRetiredSeasonTrial.writeCompact || !reusable.isEmpty {
                var selected: [Int: FiledPlayerSeasons] = [:]
                var sourceBytes = 0
                for id in remaining.keys.sorted() {
                    // An orphaned row from a replaced batch can go back through legacy serialization.
                    guard let entry = remaining[id], let size = entry.originalByteCount,
                          size <= CompactRetiredSeasonTrial.byteLimit - sourceBytes else { continue }
                    selected[id] = entry
                    sourceBytes += size
                    if selected.count == CompactRetiredSeasonTrial.playerLimit { break }
                }
                if !selected.isEmpty {
                    reusable.append(try CompactRetiredSeasonBatch(selected, sourceBytes: sourceBytes, encoder: encoder))
                    for id in selected.keys { remaining.removeValue(forKey: id) }
                }
            }
            compactBatches = reusable.isEmpty ? nil : reusable
            let page = CareerArchivePage.storing(try encoder.encode(remaining))'''),
    ('''            return try decoder.decode([Int: FiledPlayerSeasons].self, from: page.read())''',
     '''            var records = try decoder.decode([Int: FiledPlayerSeasons].self, from: page.read())
            for batch in compactBatches ?? [] {
                for (id, entry) in try batch.read() {
                    guard records.updateValue(entry, forKey: id) == nil else { throw CocoaError(.fileReadCorruptFile) }
                }
            }
            return records'''),
    ('try RetiredHistoryPage(retired, encoder: encoder)', 'try RetiredHistoryPage(retired, cached: cached, encoder: encoder)'),
    ('                let dynasty = Dynasty(live:', '                var dynasty = Dynasty(live:'),
    ('''                let version = vaultMedicalIsFiled ? 8 : vaultTransactionsAreFiled ? 7
                    : (dynasty.hasCompressedArchives ? 5 : rawVersion)
                envelope = Envelope(version: version, dynasty: dynasty)''',
     '''                let baseVersion = vaultMedicalIsFiled ? 8 : vaultTransactionsAreFiled ? 7
                    : (dynasty.hasCompressedArchives ? 5 : rawVersion)
                let hasCompact = retiredPage?.compactBatches != nil
                if hasCompact { dynasty.compactBaseVersion = baseVersion }
                envelope = Envelope(version: hasCompact ? CompactRetiredSeasonTrial.version : baseVersion, dynasty: dynasty)'''),
    ('            guard version <= 8 else { throw FormatError.newerVersion }',
     '            guard version <= 8 || version == CompactRetiredSeasonTrial.version else { throw FormatError.newerVersion }'),
    ('        var retiredHistory: RetiredHistoryPage?\n', '        var retiredHistory: RetiredHistoryPage?\n        var compactBaseVersion: Int?\n'),
    ('        case 2, 3, 4, 5, 6, 7, 8:', '        case 2, 3, 4, 5, 6, 7, 8, CompactRetiredSeasonTrial.version:'),
    ('''            let sizes = dynasty.expandedPages ?? [:]
            let uncompressed = envelope.version < 5
            let filmIsRequired = envelope.version == 6
            let transactionsAreRequired = envelope.version == 7
            let medicalIsRequired = envelope.version == 8''',
     '''            let packed = envelope.version == CompactRetiredSeasonTrial.version
            let baseVersion = dynasty.compactBaseVersion ?? envelope.version
            guard packed == (dynasty.compactBaseVersion != nil),
                  packed == (dynasty.retiredHistory?.compactBatches != nil),
                  !packed || ((4...8).contains(baseVersion) && dynasty.retiredHistory?.compactBatches?.isEmpty == false)
            else { throw CocoaError(.fileReadCorruptFile) }
            let sizes = dynasty.expandedPages ?? [:]
            let uncompressed = baseVersion < 5
            let filmIsRequired = baseVersion == 6
            let transactionsAreRequired = baseVersion == 7
            let medicalIsRequired = baseVersion == 8'''),
    ('envelope.version != 2 || dynasty.vault', 'baseVersion != 2 || dynasty.vault'),
    ('envelope.version != 3 || dynasty.vault', 'baseVersion != 3 || dynasty.vault'),
    ('(envelope.version == 4) else', '(baseVersion == 4) else'),
])

patch(driver, [
    ('case "stage":', '''case "retired-career-measure":
    precondition(arguments.count == 5)
    try WholeCareerRetiredSeasonProbe.run(baseline: folder(arguments[2]), trial: folder(arguments[3]), age: Int(arguments[4])!, id: id)

case "stage":'''),
])
