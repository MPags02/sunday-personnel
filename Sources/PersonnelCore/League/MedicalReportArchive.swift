import Foundation

struct InjuryValuationTotals: Codable, Equatable {
    private(set) var count = 0
    private(set) var weeks = 0

    mutating func record(_ report: InjuryRecord) {
        guard report.expectedWeeks > 0 else { return }
        count += 1
        weeks += report.weeksForValuation
    }

    mutating func add(_ other: Self) {
        count += other.count
        weeks += other.weeks
    }
}

/// Closed reports. Verify the page at open and decode a single player's full history on demand.
struct FiledMedicalReports: Codable, Equatable {
    private struct ValuationIndex: Codable, Equatable {
        let seasons: [Int: InjuryValuationTotals]
        let checksum: UInt64

        init(_ reports: [InjuryRecord], pageChecksum: UInt64) {
            var seasons: [Int: InjuryValuationTotals] = [:]
            for report in reports where report.expectedWeeks > 0 {
                seasons[report.year, default: InjuryValuationTotals()].record(report)
            }
            self.seasons = seasons
            checksum = Self.signature(seasons, pageChecksum: pageChecksum)
        }

        func matches(pageChecksum: UInt64, recordCount: Int) -> Bool {
            guard recordCount > 0 else { return false }
            var remaining = recordCount
            for season in seasons.values {
                guard season.count > 0, season.count <= remaining else { return false }
                remaining -= season.count
            }
            return Self.signature(seasons, pageChecksum: pageChecksum) == checksum
        }

        private static func signature(_ seasons: [Int: InjuryValuationTotals], pageChecksum: UInt64) -> UInt64 {
            var hash = (pageChecksum ^ UInt64(seasons.count)) &* 1_099_511_628_211
            for year in seasons.keys.sorted() {
                let season = seasons[year]!
                for value in [year, season.count, season.weeks] {
                    hash = (hash ^ UInt64(truncatingIfNeeded: value)) &* 1_099_511_628_211
                }
            }
            return hash
        }
    }

    private enum CodingKeys: String, CodingKey { case count, bytes, checksum, valuationIndex }

    let count: Int
    private let bytes: Data
    private let checksum: UInt64
    private let valuationIndex: ValuationIndex?

    init(_ reports: [InjuryRecord]) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        bytes = try encoder.encode(reports)
        count = reports.count
        checksum = Self.signature(bytes, count: count)
        valuationIndex = ValuationIndex(reports, pageChecksum: checksum)
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        count = try values.decode(Int.self, forKey: .count)
        bytes = try values.decode(Data.self, forKey: .bytes)
        checksum = try values.decode(UInt64.self, forKey: .checksum)
        // The optional index can be rebuilt from the authoritative reports. Old or unusable indexes read those reports.
        if let candidate = try? values.decode(ValuationIndex.self, forKey: .valuationIndex),
           candidate.matches(pageChecksum: checksum, recordCount: count) {
            valuationIndex = candidate
        } else {
            valuationIndex = nil
        }
    }

    func valuationTotals(since year: Int) -> InjuryValuationTotals {
        var totals = InjuryValuationTotals()
        if let valuationIndex {
            for (season, absences) in valuationIndex.seasons where season >= year { totals.add(absences) }
        } else {
            for report in (try? read()) ?? [] where report.year >= year { totals.record(report) }
        }
        return totals
    }

    func validate() throws {
        guard count > 0, bytes.starts(with: Data("bplist00".utf8)),
              Self.signature(bytes, count: count) == checksum else { throw CocoaError(.fileReadCorruptFile) }
    }

    private static func signature(_ bytes: Data, count: Int) -> UInt64 {
        (CareerArchivePage.checksum(of: bytes) ^ UInt64(count)) &* 1_099_511_628_211
    }

    func read() throws -> [InjuryRecord] {
        let reports = try PropertyListDecoder().decode([InjuryRecord].self, from: bytes)
        guard reports.count == count else { throw CocoaError(.fileReadCorruptFile) }
        return reports
    }
}

@propertyWrapper public struct MedicalReportArchive: Codable, Equatable {
    var live: [Int: [InjuryRecord]]?
    var filed: [Int: FiledMedicalReports] = [:]

    public init(wrappedValue: [Int: [InjuryRecord]]?) { live = wrappedValue }

    // Public dictionary and standalone Codable keep the legacy, fully decoded layout.
    public var wrappedValue: [Int: [InjuryRecord]]? {
        get {
            guard !filed.isEmpty else { return live }
            var reports = live ?? [:]
            for player in filed.keys { reports[player] = records(for: player) }
            return reports
        }
        set {
            live = newValue
            filed = [:]
        }
    }

    func records(for player: Int) -> [InjuryRecord]? {
        guard let page = filed[player], let closed = try? page.read() else { return live?[player] }
        return closed + (live?[player] ?? [])
    }

    func valuationTotals(for player: Int, since year: Int) -> InjuryValuationTotals {
        var totals = filed[player]?.valuationTotals(since: year) ?? InjuryValuationTotals()
        for report in live?[player] ?? [] where report.year >= year { totals.record(report) }
        return totals
    }

    public init(from decoder: Decoder) throws {
        live = try decoder.singleValueContainer().decode([Int: [InjuryRecord]]?.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(wrappedValue)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        if lhs.live == rhs.live && lhs.filed == rhs.filed { return true }
        return lhs.wrappedValue == rhs.wrappedValue
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: MedicalReportArchive.Type, forKey key: Key) throws -> MedicalReportArchive {
        MedicalReportArchive(wrappedValue: try decodeIfPresent([Int: [InjuryRecord]].self, forKey: key))
    }
}

extension KeyedEncodingContainer {
    mutating func encode(_ value: MedicalReportArchive, forKey key: Key) throws {
        try encodeIfPresent(value.wrappedValue, forKey: key)
    }
}
