import Foundation

/// Closed reports from before retirement. Verify the bytes at open and decode a single player on demand.
struct FiledMedicalReports: Codable, Equatable {
    let count: Int
    private let bytes: Data
    private let checksum: UInt64

    init(_ reports: [InjuryRecord]) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        bytes = try encoder.encode(reports)
        count = reports.count
        checksum = Self.signature(bytes, count: count)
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
