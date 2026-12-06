import Foundation

struct FiledTransactionYear: Codable, Equatable {
    let count: Int
    private let bytes: Data
    private let checksum: UInt64

    init(_ entries: [LeagueTransaction]) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        bytes = try encoder.encode(entries)
        count = entries.count
        checksum = Self.signature(bytes, count: count)
    }

    func validate() throws {
        guard count >= 0, bytes.starts(with: Data("bplist00".utf8)),
              Self.signature(bytes, count: count) == checksum else { throw CocoaError(.fileReadCorruptFile) }
    }

    private static func signature(_ bytes: Data, count: Int) -> UInt64 {
        (CareerArchivePage.checksum(of: bytes) ^ UInt64(count)) &* 1_099_511_628_211
    }

    func read() -> [LeagueTransaction]? {
        guard let entries = try? PropertyListDecoder().decode([LeagueTransaction].self, from: bytes),
              entries.count == count else { return nil }
        return entries
    }
}

/// Preserve the original ledger dictionary for callers, while callers selecting a year
/// can read that year without rebuilding any other completed seasons.
@propertyWrapper public struct MarketTransactionHistory: Codable, Equatable {
    private var live: [Int: [LeagueTransaction]]?
    private var filed: [Int: FiledTransactionYear] = [:]

    public var wrappedValue: [Int: [LeagueTransaction]]? {
        get {
            guard !filed.isEmpty else { return live }
            var entries = live ?? [:]
            for (year, page) in filed { entries[year] = page.read() }
            return entries
        }
        set {
            live = newValue
            filed = [:]
        }
    }

    public init(wrappedValue: [Int: [LeagueTransaction]]?) { live = wrappedValue }

    public init(from decoder: Decoder) throws {
        live = try decoder.singleValueContainer().decode([Int: [LeagueTransaction]]?.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(wrappedValue)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        if lhs.live == rhs.live && lhs.filed == rhs.filed { return true }
        return lhs.wrappedValue == rhs.wrappedValue
    }

    var years: Set<Int> { Set(live?.keys.map { $0 } ?? []).union(filed.keys) }

    func entries(in year: Int) -> [LeagueTransaction]? { live?[year] ?? filed[year]?.read() }

    func count(in year: Int) -> Int { live?[year]?.count ?? filed[year]?.count ?? 0 }

    mutating func append(_ entry: LeagueTransaction, to year: Int) {
        if live == nil { live = [:] }
        if let page = filed.removeValue(forKey: year) { live?[year] = page.read() }
        live?[year, default: []].append(entry)
    }

    mutating func fileYears(before cutoff: Int) {
        guard let years = live?.keys.filter({ $0 < cutoff }) else { return }
        for year in years {
            guard let entries = live?[year], let page = try? FiledTransactionYear(entries) else { continue }
            filed[year] = page
            live?.removeValue(forKey: year)
        }
    }

    mutating func removeYears(_ selection: Set<Int>) -> (inline: [Int: [LeagueTransaction]], filed: [Int: FiledTransactionYear]) {
        var inline: [Int: [LeagueTransaction]] = [:]
        var pages: [Int: FiledTransactionYear] = [:]
        for year in selection {
            inline[year] = live?.removeValue(forKey: year)
            pages[year] = filed.removeValue(forKey: year)
        }
        return (inline, pages)
    }

    mutating func restore(_ inline: [Int: [LeagueTransaction]], filed pages: [Int: FiledTransactionYear]) {
        if !inline.isEmpty {
            live = (live ?? [:]).merging(inline) { existing, _ in existing }
        }
        for (year, page) in pages where live?[year] == nil && filed[year] == nil {
            filed[year] = page
        }
    }
}

// Synthesized LeagueMarket Codable still reads and writes the original optional dictionary.
extension KeyedDecodingContainer {
    func decode(_ type: MarketTransactionHistory.Type, forKey key: Key) throws -> MarketTransactionHistory {
        MarketTransactionHistory(wrappedValue: try decodeIfPresent([Int: [LeagueTransaction]].self, forKey: key))
    }
}

extension KeyedEncodingContainer {
    mutating func encode(_ history: MarketTransactionHistory, forKey key: Key) throws {
        try encodeIfPresent(history.wrappedValue, forKey: key)
    }
}
