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

fileprivate struct PlayoffSeasonCoverage {
    var booksOnFile = 0
    var leagueGamesPlayed = 0
}

public struct PlayerPlayoffRecord {
    public let games: [PlayoffAppearance]
    public let total: PlayerLine
    public let booksOnFile, leagueGamesPlayed: Int
    private let coverageByYear: [Int: PlayoffSeasonCoverage]

    fileprivate init(games: [PlayoffAppearance], coverageByYear: [Int: PlayoffSeasonCoverage]) {
        self.games = games
        self.coverageByYear = coverageByYear
        total = games.reversed().reduce(into: PlayerLine()) { $0.add($1.player.line) }
        booksOnFile = coverageByYear.values.reduce(0) { $0 + $1.booksOnFile }
        leagueGamesPlayed = coverageByYear.values.reduce(0) { $0 + $1.leagueGamesPlayed }
    }

    /// Filter already-loaded appearances and coverage without opening any game books again.
    public func duringSeason(_ year: Int) -> PlayerPlayoffRecord {
        let coverage = coverageByYear[year].map { [year: $0] } ?? [:]
        return PlayerPlayoffRecord(games: games.filter { $0.year == year }, coverageByYear: coverage)
    }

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

    /// Select the same finals as the yearly playoff list without building and sorting every round.
    func recordedChampionships() -> [Int: RecordedPlayoffGame] {
        let boxes = (otherPlayoffBooks ?? []).filter { $0.week == 22 }
        var featured: [Int: Set<Int>] = [:]
        var finals: [Int: RecordedPlayoffGame] = [:]
        func keep(_ game: RecordedPlayoffGame) {
            let result = game.result
            if let existing = finals[result.year], existing.result.fixture >= result.fixture { return }
            finals[result.year] = game
        }
        for film in filmArchive ?? [] where film.week > 18 {
            if !boxes.isEmpty { featured[film.year, default: []].insert(film.fixture) }
            if film.week == 22 { keep(.film(film)) }
        }
        for box in boxes where featured[box.year]?.contains(box.fixture) != true {
            keep(.box(box))
        }
        return finals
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

    /// Group the requested playoff headers without opening their game books.
    internal func recordedPlayoffGames(in years: Set<Int>) -> [Int: [RecordedPlayoffGame]] {
        guard !years.isEmpty else { return [:] }
        var featured: [Int: Set<Int>] = [:]
        var games: [Int: [RecordedPlayoffGame]] = [:]
        let films = filmArchive ?? []
        for index in films.indices {
            let year = films[index].year
            guard years.contains(year), films[index].week > 18 else { continue }
            let film = films[index]
            featured[year, default: []].insert(film.fixture)
            games[year, default: []].append(.film(film))
        }
        let boxes = otherPlayoffBooks ?? []
        for index in boxes.indices {
            let year = boxes[index].year
            guard years.contains(year), featured[year]?.contains(boxes[index].fixture) != true else { continue }
            games[year, default: []].append(.box(boxes[index]))
        }
        return games.mapValues { season in
            season.sorted { ($0.result.week, $0.result.fixture) > ($1.result.week, $1.result.fixture) }
        }
    }

    /// Player lines come from the participating club at kickoff, including archived or retired athletes.
    func playoffRecord(for player: Int, season: Int? = nil) -> PlayerPlayoffRecord {
        playoffRecord(for: player, season: season, checkingCancellation: {})
    }

    func playoffRecord(for player: Int, season: Int?, checkingCancellation: () throws -> Void) rethrows -> PlayerPlayoffRecord {
        try checkingCancellation()
        var games: [PlayoffAppearance] = []
        var recorded: [Int: Set<Int>] = [:]
        func read(year: Int, week: Int, fixture: Int, home: Int, away: Int, homePoints: Int,
                  awayPoints: Int, participants: Set<Int>?, book: ArchivedGameBook?) {
            guard let book, recorded[year, default: []].insert(fixture).inserted else { return }
            guard participants?.contains(player) != false else { return }
            guard let decoded = book.read() else {
                recorded[year]?.remove(fixture)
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
        var coverage = recorded.mapValues { PlayoffSeasonCoverage(booksOnFile: $0.count) }
        // Fourteen entrants play thirteen elimination games in a completed postseason.
        for finished in history where finished.year != year && (season == nil || finished.year == season) {
            coverage[finished.year, default: PlayoffSeasonCoverage()].leagueGamesPlayed = 13
        }
        if season == nil || season == year {
            coverage[year, default: PlayoffSeasonCoverage()].leagueGamesPlayed = schedule.filter { $0.week > 18 && $0.played }.count
        }
        return PlayerPlayoffRecord(games: games, coverageByYear: coverage)
    }
}
