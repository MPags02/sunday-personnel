import Foundation

/// A checked page of older signing reports. The player index can be read without decoding the reports.
struct SigningReportPage: Codable, Equatable {
    let players: [Int]
    private let bytes: Data
    private let expandedSize: Int?
    private let checksum: UInt64

    init(_ reports: [Int: SigningReport], encoder: PropertyListEncoder) throws {
        let page = CareerArchivePage.storing(try encoder.encode(reports), trimBackingStorage: true)
        players = reports.keys.sorted()
        bytes = page.bytes
        expandedSize = page.expandedSize
        checksum = Self.signature(bytes, players: players, expandedSize: expandedSize)
    }

    func validate(bucket: Int, inline: [Int: SigningReport]?) throws {
        guard !players.isEmpty, !bytes.isEmpty,
              zip(players, players.dropFirst()).allSatisfy({ $0.0 < $0.1 }),
              players.allSatisfy({ SigningReportHistory.bucket(for: $0) == bucket && inline?[$0] == nil }),
              checksum == Self.signature(bytes, players: players, expandedSize: expandedSize) else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    func read() throws -> [Int: SigningReport] {
        let raw = try CareerArchivePage(bytes, expandedSize: expandedSize).read()
        let reports = try PropertyListDecoder().decode([Int: SigningReport].self, from: raw)
        guard reports.count == players.count, players.allSatisfy({ reports[$0] != nil }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return reports
    }

    private static func signature(_ bytes: Data, players: [Int], expandedSize: Int?) -> UInt64 {
        let initial = (CareerArchivePage.checksum(of: bytes) ^ UInt64(truncatingIfNeeded: expandedSize ?? 0)) &* 1_099_511_628_211
        return players.reduce(initial) { ($0 ^ UInt64(truncatingIfNeeded: $1)) &* 1_099_511_628_211 }
    }
}

@propertyWrapper public struct SigningReportHistory: Codable, Equatable {
    var live: [Int: SigningReport]?
    var filed: [Int: SigningReportPage] = [:]

    public init(wrappedValue: [Int: SigningReport]?) { live = wrappedValue }

    public var wrappedValue: [Int: SigningReport]? {
        get {
            guard !filed.isEmpty else { return live }
            var all = live ?? [:]
            for page in filed.values {
                if let reports = try? page.read() { all.merge(reports) { current, _ in current } }
            }
            return all
        }
        set {
            live = newValue
            filed = [:]
        }
    }

    static func bucket(for player: Int) -> Int { player & 31 }

    func report(for player: Int) -> SigningReport? {
        if let report = live?[player] { return report }
        guard let page = filed[Self.bucket(for: player)], page.players.contains(player) else { return nil }
        return try? page.read()[player]
    }

    mutating func record(_ report: SigningReport, for player: Int) {
        if live == nil { live = [:] }
        live?[player] = report
    }

    /// Retain unchanged pages and touch only buckets with reports to move or replace.
    mutating func file(before cutoff: Int, keeping personnel: Set<Int>, encoder: PropertyListEncoder) throws {
        var additions: [Int: [Int: SigningReport]] = [:]
        var removals: [Int: [Int]] = [:]
        for (id, report) in live ?? [:] where report.year < cutoff && !personnel.contains(id) {
            additions[Self.bucket(for: id), default: [:]][id] = report
            live?[id] = nil
        }
        for (bucket, page) in filed {
            let changed = page.players.filter { personnel.contains($0) || live?[$0] != nil }
            if !changed.isEmpty { removals[bucket] = changed }
        }
        for bucket in Set(additions.keys).union(removals.keys) {
            var reports = try filed[bucket]?.read() ?? [:]
            for id in removals[bucket] ?? [] {
                if let report = reports.removeValue(forKey: id), live?[id] == nil { record(report, for: id) }
            }
            reports.merge(additions[bucket] ?? [:]) { _, current in current }
            filed[bucket] = reports.isEmpty ? nil : try SigningReportPage(reports, encoder: encoder)
        }
    }

    public init(from decoder: Decoder) throws {
        live = try decoder.singleValueContainer().decode([Int: SigningReport]?.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(wrappedValue)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        (lhs.live == rhs.live && lhs.filed == rhs.filed) || lhs.wrappedValue == rhs.wrappedValue
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: SigningReportHistory.Type, forKey key: Key) throws -> SigningReportHistory {
        SigningReportHistory(wrappedValue: try decodeIfPresent([Int: SigningReport].self, forKey: key))
    }
}

extension KeyedEncodingContainer {
    mutating func encode(_ value: SigningReportHistory, forKey key: Key) throws {
        try encodeIfPresent(value.wrappedValue, forKey: key)
    }
}
