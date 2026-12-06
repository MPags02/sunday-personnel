import Foundation

/// The result attached to a saved box, whether or not highlight film was retained.
public protocol GameBookFixture {
    var year: Int { get }
    var week: Int { get }
    var fixture: Int { get }
    var home: Int { get }
    var away: Int { get }
    var homePoints: Int { get }
    var awayPoints: Int { get }
}

extension FilmEntry: GameBookFixture {}

public struct GameBook: Codable, Equatable {
    public struct Total: Codable, Equatable, Identifiable {
        public let label: String
        public let away, home: Int
        public var id: String { label }
    }

    public struct Player: Codable, Equatable, Identifiable {
        public let id: Int
        public let name: String
        public let position: Position?
        public let age: Int?
        public let line: PlayerLine
    }

    public let totals: [Total]
    public let away, home: [Player]
    public let sackPlays: [PlayEvent]?

    init(game: GameRecord, clubs: [GameClub]) {
        sackPlays = game.events.filter { $0.kind == .sack }
        totals = BoxStat.allCases.compactMap { stat in
            if stat == .passesDefended && game.chartsPassBreakups != true { return nil }
            let visiting = game.events.compactMap { stat.contribution($0, for: game.awayID) }
            let hosting = game.events.compactMap { stat.contribution($0, for: game.homeID) }
            if (stat == .onside || stat == .progressions) && visiting.isEmpty && hosting.isEmpty { return nil }
            return Total(label: stat.rawValue, away: visiting.reduce(0, +), home: hosting.reduce(0, +))
        }
        func participants(_ club: Int) -> [Player] {
            let roster = Dictionary(uniqueKeysWithValues: clubs[club].players.map { ($0.id, $0) })
            let players = game.participants(for: club).compactMap { id -> Player? in
                guard let line = game.players[id] else { return nil }
                let player = roster[id]
                return Player(id: id, name: player?.name ?? "Player #\(id)", position: player?.position, age: player?.age, line: line)
            }
            return players.sorted { lhs, rhs in
                let a = lhs.position == .qb ? lhs.line.attempts + lhs.line.sacksTaken : 0
                let b = rhs.position == .qb ? rhs.line.attempts + rhs.line.sacksTaken : 0
                if a != b { return a > b }
                return lhs.line.snaps == rhs.line.snaps ? lhs.id < rhs.id : lhs.line.snaps > rhs.line.snaps
            }
        }
        away = participants(game.awayID)
        home = participants(game.homeID)
    }
}

/// Keep opening a long career independent of decoding hundreds of past box scores.
public struct ArchivedGameBook: Codable, Equatable {
    private let page: CareerArchivePage

    private enum CodingKeys: String, CodingKey { case data }

    init?(_ book: GameBook) {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let encoded = try? encoder.encode(book) else { return nil }
        page = Self.compactPage(encoded)
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try fields.decode(Data.self, forKey: .data)
        page = Self.compactPage(raw)
    }

    private static func compactPage(_ raw: Data) -> CareerArchivePage {
        let page = CareerArchivePage.storing(raw)
        guard let expandedSize = page.expandedSize else { return page }
        // A compressed Data slice can still own the original, larger allocation.
        let bytes = page.bytes.withUnsafeBytes { Data($0) }
        return CareerArchivePage(bytes, expandedSize: expandedSize)
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(page.read(), forKey: .data)
    }

    public func read() -> GameBook? { try? PropertyListDecoder().decode(GameBook.self, from: page.read()) }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        if lhs.page == rhs.page { return true }
        guard let book = lhs.read() else { return false }
        return book == rhs.read()
    }
}
