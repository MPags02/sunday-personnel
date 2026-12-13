import Foundation

enum RetiredProfileExperiment {
    static let version = 9_001
    static let writePacked = ProcessInfo.processInfo.environment["SUNDAY_PACKED_RETIREES"] == "1"
}

@propertyWrapper public struct RetiredProfileStorage: Codable, Equatable {
    var live: [RetiredPlayer]?
    var files: [IndexedProfiles] = []

    public init(wrappedValue: [RetiredPlayer]?) { live = wrappedValue }

    public var wrappedValue: [RetiredPlayer]? {
        get {
            guard !files.isEmpty else { return live }
            return materialize(files) + (live ?? [])
        }
        set {
            live = newValue
            files = []
        }
    }

    private func materialize(_ files: [IndexedProfiles]) -> [RetiredPlayer] {
        var players: [RetiredPlayer] = []
        for index in files {
            for group in index.groups.indices {
                // Files are checked before the restored career is returned.
                guard let rows = try? index.group(group) else { preconditionFailure("Invalid verified retirement profile") }
                players.append(contentsOf: rows)
            }
        }
        return players
    }

    var count: Int { files.reduce(live?.count ?? 0) { $0 + $1.identities.count } }

    var ids: [Int] { files.flatMap { $0.identities.map(\.player) } + (live ?? []).map(\.id) }

    var identities: [RetiredProfileIdentity] { files.flatMap(\.identities) + (live ?? []).map(RetiredProfileIdentity.init) }


    func record(at index: Int) throws -> RetiredPlayer? {
        guard index >= 0 else { return nil }
        var remaining = index
        for file in files {
            if remaining < file.identities.count { return try file.read(at: remaining) }
            remaining -= file.identities.count
        }
        guard let live, live.indices.contains(remaining) else { return nil }
        return live[remaining]
    }

    mutating func append(_ retiree: RetiredPlayer) {
        if live == nil { live = [] }
        live?.append(retiree)
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.singleValueContainer()
        live = values.decodeNil() ? nil : try values.decode([RetiredPlayer].self)
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.singleValueContainer()
        if let retirees = wrappedValue { try values.encode(retirees) }
        else { try values.encodeNil() }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        (lhs.live == rhs.live && lhs.files == rhs.files) || lhs.wrappedValue == rhs.wrappedValue
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: RetiredProfileStorage.Type, forKey key: Key) throws -> RetiredProfileStorage {
        try decodeIfPresent(type, forKey: key) ?? RetiredProfileStorage(wrappedValue: nil)
    }
}

extension KeyedEncodingContainer {
    mutating func encode(_ value: RetiredProfileStorage, forKey key: Key) throws {
        try encodeIfPresent(value.wrappedValue, forKey: key)
    }
}

extension Career {
    var retiredProfiles: RetiredProfileStorage {
        get { _retirees }
        _modify { yield &_retirees }
    }

    mutating func recordRetirement(_ retiree: RetiredPlayer) {
        retiredProfiles.append(retiree)
    }
}
