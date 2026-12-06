import Foundation

/// Featured playoff games already have a book in the film archive.
public struct PlayoffGameBook: Codable, Equatable, GameBookFixture {
    public let year, week, fixture, home, away, homePoints, awayPoints: Int
    let participants: Set<Int>
    public let book: ArchivedGameBook

    init(year: Int, fixture: Fixture, game: GameRecord, participants: Set<Int>, book: ArchivedGameBook) {
        self.year = year
        self.week = fixture.week
        self.fixture = fixture.id
        home = fixture.home
        away = fixture.away
        homePoints = game.homePoints
        awayPoints = game.awayPoints
        self.participants = participants
        self.book = book
    }
}

public enum RecordedPlayoffGame: Identifiable {
    case film(FilmEntry)
    case box(PlayoffGameBook)

    public var result: any GameBookFixture {
        switch self {
        case .film(let game): return game
        case .box(let game): return game
        }
    }

    public var id: Int { result.year * 1_000 + result.fixture }
}

public struct PlayoffAppearance: Identifiable {
    public let year, week, fixture, club, home, away, homePoints, awayPoints: Int
    public let player: GameBook.Player
    public var id: Int { year * 1_000 + fixture }
    public func result(in game: Career) -> String {
        game.gameResult(for: club, home: home, away: away, homePoints: homePoints, awayPoints: awayPoints)
    }
}

public struct PlayerPlayoffRecord {
    public let games: [PlayoffAppearance]
    public let total: PlayerLine
    public let booksOnFile, leagueGamesPlayed: Int
    public var coverage: String? {
        guard booksOnFile < leagueGamesPlayed else { return nil }
        return "Partial league records · \(booksOnFile) of \(leagueGamesPlayed) playoff games on file"
    }
    public var appearanceCount: String {
        let count = games.count
        return "\(count) \(count == 1 ? "appearance" : "appearances")" + (coverage == nil ? "" : " on file")
    }
}

public extension Career {
    func recordedPlayoffGames(in year: Int) -> [RecordedPlayoffGame] {
        let films = (filmArchive ?? []).filter { $0.year == year && $0.week > 18 }
        let featured = Set(films.map(\.fixture))
        let others = (otherPlayoffBooks ?? []).filter { $0.year == year && !featured.contains($0.fixture) }
        let games = films.map(RecordedPlayoffGame.film) + others.map(RecordedPlayoffGame.box)
        return games.sorted { ($0.result.week, $0.result.fixture) > ($1.result.week, $1.result.fixture) }
    }

    func opposingPlayoffBook(year: Int, fixture: Int) -> PlayoffGameBook? {
        otherPlayoffBooks?.last { $0.year == year && $0.fixture == fixture }
    }

    var hasPlayedPlayoffs: Bool { !history.isEmpty || schedule.contains { $0.week > 18 && $0.played } }

    var playedPlayoffYears: [Int] {
        var years = Set(history.map(\.year))
        if schedule.contains(where: { $0.week > 18 && $0.played }) { years.insert(year) }
        return years.sorted(by: >)
    }

    /// Player lines come from the participating club at kickoff, including archived or retired athletes.
    func playoffRecord(for player: Int, season: Int? = nil) -> PlayerPlayoffRecord {
        playoffRecord(for: player, season: season, checkingCancellation: {})
    }

    func playoffRecord(for player: Int, season: Int?, checkingCancellation: () throws -> Void) rethrows -> PlayerPlayoffRecord {
        try checkingCancellation()
        var games: [PlayoffAppearance] = []
        var recorded: Set<Int> = []
        func read(year: Int, week: Int, fixture: Int, home: Int, away: Int, homePoints: Int,
                  awayPoints: Int, participants: Set<Int>?, book: ArchivedGameBook?) {
            guard let book, recorded.insert(year * 1_000 + fixture).inserted else { return }
            guard participants?.contains(player) != false else { return }
            guard let decoded = book.read() else {
                recorded.remove(year * 1_000 + fixture)
                return
            }
            let visitor = decoded.away.first { $0.id == player }
            guard let individual = visitor ?? decoded.home.first(where: { $0.id == player }) else { return }
            games.append(PlayoffAppearance(year: year, week: week, fixture: fixture,
                club: visitor == nil ? home : away, home: home, away: away, homePoints: homePoints,
                awayPoints: awayPoints, player: individual))
        }
        for entry in filmArchive ?? [] where entry.week > 18 && (season == nil || season == entry.year) {
            try checkingCancellation()
            read(year: entry.year, week: entry.week, fixture: entry.fixture, home: entry.home,
                 away: entry.away, homePoints: entry.homePoints, awayPoints: entry.awayPoints,
                 participants: entry.playoffParticipants, book: entry.gameBook)
        }
        for entry in otherPlayoffBooks ?? [] where season == nil || season == entry.year {
            try checkingCancellation()
            read(year: entry.year, week: entry.week, fixture: entry.fixture, home: entry.home,
                 away: entry.away, homePoints: entry.homePoints, awayPoints: entry.awayPoints,
                 participants: entry.participants, book: entry.book)
        }
        try checkingCancellation()
        games.sort { ($0.year, $0.week, $0.fixture) > ($1.year, $1.week, $1.fixture) }
        var total = PlayerLine()
        for game in games.reversed() { total.add(game.player.line) }
        // Fourteen entrants play thirteen elimination games in a completed postseason.
        let previous = Set(history.map(\.year)).filter { $0 != year && (season == nil || $0 == season) }
        let current = season == nil || season == year ? schedule.filter { $0.week > 18 && $0.played }.count : 0
        return PlayerPlayoffRecord(games: games, total: total, booksOnFile: recorded.count,
                                   leagueGamesPlayed: previous.count * 13 + current)
    }
}
