import Foundation

/// A historical scouting file for a player who has left the personnel pool.
struct FiledDraftProspect: Codable, Equatable {
    private let bytes: Data
    private let checksum: UInt64

    init(_ prospect: Prospect, using encoder: PropertyListEncoder) throws {
        bytes = try encoder.encode(prospect)
        checksum = Self.signature(bytes, player: prospect.id)
    }

    func validate(player: Int) throws {
        guard bytes.starts(with: Data("bplist00".utf8)),
              Self.signature(bytes, player: player) == checksum else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    func read(player: Int) throws -> Prospect {
        let prospect = try PropertyListDecoder().decode(Prospect.self, from: bytes)
        guard prospect.id == player else { throw CocoaError(.fileReadCorruptFile) }
        return prospect
    }

    private static func signature(_ bytes: Data, player: Int) -> UInt64 {
        (CareerArchivePage.checksum(of: bytes) ^ UInt64(truncatingIfNeeded: player)) &* 1_099_511_628_211
    }
}

@propertyWrapper public struct DraftProspectArchive: Codable, Equatable {
    var live: [Int: Prospect]?
    var filed: [Int: FiledDraftProspect] = [:]

    public init(wrappedValue: [Int: Prospect]?) { live = wrappedValue }

    public var wrappedValue: [Int: Prospect]? {
        get {
            guard !filed.isEmpty else { return live }
            var all = live ?? [:]
            for (id, file) in filed where all[id] == nil { all[id] = try? file.read(player: id) }
            return all
        }
        set {
            live = newValue
            filed = [:]
        }
    }

    var isPresent: Bool { live != nil || !filed.isEmpty }

    func prospect(for id: Int) -> Prospect? {
        live?[id] ?? (try? filed[id]?.read(player: id))
    }

    mutating func record(_ prospect: Prospect) {
        if live == nil { live = [:] }
        live?[prospect.id] = prospect
        filed[prospect.id] = nil
    }

    public init(from decoder: Decoder) throws {
        live = try decoder.singleValueContainer().decode([Int: Prospect]?.self)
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
    func decode(_ type: DraftProspectArchive.Type, forKey key: Key) throws -> DraftProspectArchive {
        DraftProspectArchive(wrappedValue: try decodeIfPresent([Int: Prospect].self, forKey: key))
    }
}

extension KeyedEncodingContainer {
    mutating func encode(_ value: DraftProspectArchive, forKey key: Key) throws {
        try encodeIfPresent(value.wrappedValue, forKey: key)
    }
}
