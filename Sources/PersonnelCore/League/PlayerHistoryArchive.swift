import Foundation

/// A permanent retiree's seasons, read as one file when a historical report needs them.
struct FiledPlayerSeasons: Codable, Equatable {
    private enum CodingKeys: String, CodingKey {
        case data, firstYear, lastYear, lastName, lastNamedPosition
    }

    private let page: CareerArchivePage
    let firstYear, lastYear: Int
    let lastName: String?
    let lastNamedPosition: Position?

    init?(_ seasons: [PlayerSeason]) {
        guard let firstYear = seasons.map(\.year).min(), let lastYear = seasons.map(\.year).max() else { return nil }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(seasons) else { return nil }
        page = .storing(data, trimBackingStorage: true)
        self.firstYear = firstYear
        self.lastYear = lastYear
        let named = seasons.last { $0.name != nil }
        lastName = named?.name
        lastNamedPosition = named?.position
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        firstYear = try values.decode(Int.self, forKey: .firstYear)
        lastYear = try values.decode(Int.self, forKey: .lastYear)
        lastName = try values.decodeIfPresent(String.self, forKey: .lastName)
        lastNamedPosition = try values.decodeIfPresent(Position.self, forKey: .lastNamedPosition)
        let data = try values.decode(Data.self, forKey: .data)
        page = .storing(data, trimBackingStorage: true)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        // Leave the original plist on disk so saves work with all existing archive readers.
        try values.encode(page.read(), forKey: .data)
        try values.encode(firstYear, forKey: .firstYear)
        try values.encode(lastYear, forKey: .lastYear)
        try values.encodeIfPresent(lastName, forKey: .lastName)
        try values.encodeIfPresent(lastNamedPosition, forKey: .lastNamedPosition)
    }

    func contains(_ season: Int) -> Bool { firstYear <= season && season <= lastYear }

    func read() -> [PlayerSeason]? {
        read([PlayerSeason].self)
    }

    func read<Rows: Decodable>(_ type: Rows.Type) -> Rows? {
        try? PropertyListDecoder().decode(type, from: page.read())
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.page == rhs.page || lhs.read() == rhs.read()
    }
}

/// Preserve the public dictionary and its original Codable representation. The career's
/// simulation and disk store use the separate decoded and filed records directly.
@propertyWrapper public struct PlayerHistoryArchive: Codable, Equatable {
    var active: [Int: [PlayerSeason]]?
    var filed: [Int: FiledPlayerSeasons] = [:]

    public init(wrappedValue: [Int: [PlayerSeason]]?) { active = wrappedValue }

    public var wrappedValue: [Int: [PlayerSeason]]? {
        get {
            guard !filed.isEmpty else { return active }
            var all = active ?? [:]
            for (id, entry) in filed { all[id] = entry.read() }
            return all
        }
        set {
            active = newValue
            filed = [:]
        }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.singleValueContainer()
        active = values.decodeNil() ? nil : try values.decode([Int: [PlayerSeason]].self)
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.singleValueContainer()
        if let history = wrappedValue { try values.encode(history) }
        else { try values.encodeNil() }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        if lhs.active == rhs.active && lhs.filed == rhs.filed { return true }
        return lhs.wrappedValue == rhs.wrappedValue
    }

    var count: Int { (active?.count ?? 0) + filed.count }

    func history(for id: Int, readingFiled read: (FiledPlayerSeasons) -> [PlayerSeason]? = { $0.read() }) -> [PlayerSeason]? {
        active?[id] ?? filed[id].flatMap(read)
    }

    func name(for id: Int) -> String? {
        if let cold = filed[id] { return cold.lastName }
        return active?[id]?.last(where: { $0.name != nil })?.name
    }

    func visit(in year: Int?, while needsMore: () throws -> Bool,
               includingFiled includes: (Int, FiledPlayerSeasons) -> Bool = { _, _ in true },
               readingFiled read: (FiledPlayerSeasons) -> [PlayerSeason]? = { $0.read() },
               _ visit: (Int, [PlayerSeason]) -> Void) rethrows {
        for (id, rows) in active ?? [:] {
            guard try needsMore() else { return }
            visit(id, rows)
        }
        for (id, entry) in filed where year.map(entry.contains) != false {
            guard try needsMore() else { return }
            if includes(id, entry), let rows = read(entry) { visit(id, rows) }
        }
    }

}

extension KeyedDecodingContainer {
    func decode(_ type: PlayerHistoryArchive.Type, forKey key: Key) throws -> PlayerHistoryArchive {
        try decodeIfPresent(type, forKey: key) ?? .init(wrappedValue: nil)
    }
}

extension KeyedEncodingContainer {
    mutating func encode(_ value: PlayerHistoryArchive, forKey key: Key) throws {
        try encodeIfPresent(value.wrappedValue, forKey: key)
    }
}

extension Career {
    func filedSeasons(for id: Int) -> [PlayerSeason]? { historyArchive.history(for: id) }

    func forEachPlayerHistory(in year: Int? = nil, _ visit: (Int, [PlayerSeason]) -> Void) {
        historyArchive.visit(in: year, while: { true }, visit)
    }

    /// Returns the decoded rows that were filed so a later save can identify the same legacy input.
    @discardableResult
    mutating func fileRetiredPlayerHistories(
        reusing archivedFile: (Int, [PlayerSeason]) -> FiledPlayerSeasons? = { _, _ in nil }
    ) -> [Int: [PlayerSeason]] {
        var archive = historyArchive
        let candidates = (retirees ?? []).lazy.filter { archive.active?[$0.id] != nil }.map(\.id)
        let ids = Set(candidates)
        guard !ids.isEmpty else { return [:] }
        let active = currentPersonnel()
        var filedRows: [Int: [PlayerSeason]] = [:]
        for id in ids.sorted() where active[id] == nil {
            guard let rows = archive.active?[id], let entry = archivedFile(id, rows) ?? FiledPlayerSeasons(rows) else { continue }
            archive.filed[id] = entry
            archive.active?[id] = nil
            filedRows[id] = rows
        }
        historyArchive = archive
        return filedRows
    }
}
