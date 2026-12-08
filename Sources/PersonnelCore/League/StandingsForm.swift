import Foundation

/// Wins, losses and ties against one group of opponents.
public struct SplitRecord: Equatable {
    public var wins = 0, losses = 0, ties = 0
    public var label: String { ties == 0 ? "\(wins)–\(losses)" : "\(wins)–\(losses)–\(ties)" }
}

/// A club's regular season beyond its overall record: its division and conference records and its results in order.
public struct ClubForm: Equatable {
    public enum Result: String {
        case win = "W", loss = "L", tie = "T"
    }

    public var division = SplitRecord(), conference = SplitRecord()
    /// Every regular-season result so far, oldest first.
    public var results: [Result] = []

    public var lastFive: [Result] { Array(results.suffix(5)) }

    /// The run of identical results the club is on, such as three wins.
    public var streak: (result: Result, count: Int)? {
        guard let last = results.last else { return nil }
        return (last, results.reversed().prefix { $0 == last }.count)
    }

    public var streakLabel: String? { streak.map { "\($0.result.rawValue)\($0.count)" } }
}

public extension Standings {
    /// Each club's form from the played regular-season games, indexed by club.
    static func forms(_ games: [Fixture]) -> [ClubForm] {
        var forms = Array(repeating: ClubForm(), count: 32)
        // Fixture ids keep a stable order for clubs that play twice in a week after a moved game.
        let played = games.filter { $0.week <= 18 && $0.homeScore != nil && $0.awayScore != nil }
            .sorted { ($0.week, $0.id) < ($1.week, $1.id) }
        for game in played {
            for (club, rival) in [(game.home, game.away), (game.away, game.home)] where forms.indices.contains(club) {
                let result: ClubForm.Result = game.winner.map { $0 == club ? .win : .loss } ?? .tie
                forms[club].results.append(result)
                func count(_ record: inout SplitRecord) {
                    switch result {
                    case .win: record.wins += 1
                    case .loss: record.losses += 1
                    case .tie: record.ties += 1
                    }
                }
                if club / 4 == rival / 4 { count(&forms[club].division) }
                if club / 16 == rival / 16 { count(&forms[club].conference) }
            }
        }
        return forms
    }
}

public extension PlayoffPicture {
    /// Where a club stands against the last playoff place.
    enum RaceStatus: Equatable {
        case clinchedBye, clinchedDivision, clinchedBerth, eliminated
        /// The regular season is over: the club is in the field, or missed it.
        case inField, missed
        /// Half games ahead of the first club outside the field, or behind the seventh seed.
        case ahead(halfGames: Int), behind(halfGames: Int)
        case level
        case notStarted
    }

    /// One club's line in the race: its record, the games it has left and its standing against the line.
    struct RaceLine: Equatable {
        public let club: Int
        /// The club's place in the conference order, from 1. Places 1 to 7 are the field.
        public let place: Int
        public let wins, losses, ties, gamesLeft: Int
        public let status: RaceStatus
    }

    /// The conference in race order: division leaders, wild cards, then the clubs outside the field.
    var race: [RaceLine] {
        order.enumerated().map { index, club in raceLine(club, index: index) }
    }

    /// The seventh seed's wins as things stand, counting a tie as half a win. Nil before any result.
    var lineWins: Double? {
        guard hasResults, order.count > 6 else { return nil }
        return wins(of: order[6])
    }
}
