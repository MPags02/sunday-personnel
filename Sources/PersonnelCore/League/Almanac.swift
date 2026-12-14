import Foundation

/// One line of the most valuable player vote (#487): the same production measure that picks the winner.
public struct AwardVoteLine: Identifiable, Equatable {
    public let player: Int
    public let name: String
    public let position: Position?
    public let club: Int
    /// The measure as a share of the winner's, so the winner reads 100.
    public let share: Double
    public var id: Int { player }
}

/// How far one of a club's own players moved between two season-end overalls.
public struct RatingMove: Identifiable, Equatable {
    public let player: Int
    public let name: String
    public let position: Position
    public let age, before, after: Int
    public var change: Int { after - before }
    public var id: Int { player }
}

/// A club's leader in one statistic for a season, with his place in the league table.
public struct ClubStatLeader: Identifiable {
    public let column: StatColumn
    public let title: String
    public let row: SeasonStatRow
    /// 1 for the league leader.
    public let rank: Int
    public var id: String { column.rawValue }
}

public extension Career {
    /// The top of a closed season's most valuable player vote. Empty when the season has no ballot, or when the
    /// award on file was decided under an older rule and the vote would name someone else.
    func mostValuableVote(year season: Int, limit: Int = 5) -> [AwardVoteLine] {
        mostValuableVote(year: season, limit: limit, checkingCancellation: {})
    }

    func mostValuableVote(year season: Int, limit: Int = 5,
                          checkingCancellation: () throws -> Void) rethrows -> [AwardVoteLine] {
        try checkingCancellation()
        guard let finish = history.first(where: { $0.year == season }) else { return [] }
        let lines = try honorBallot(year: season, checkingCancellation: checkingCancellation)
        try checkingCancellation()
        let ranked = AwardBallot.mostValuableRanking(lines: lines, standings: finish.standings)
        guard let top = ranked.first, top.value > 0 else { return [] }
        if let filed = honors?.first(where: { $0.year == season }), filed.mvp != top.pick.player { return [] }
        return ranked.prefix(max(0, limit)).map { entry in
            AwardVoteLine(player: entry.pick.player, name: entry.pick.name, position: entry.pick.slot.position,
                          club: entry.pick.club, share: (entry.value / top.value * 1000).rounded() / 10)
        }
    }

    /// The players now on `club` whose season-end overall moved most between `season - 1` and `season`, both
    /// seasons filed while he was with this club's league. Only a club's own roster is read, so the figures are
    /// the ones it already knows (#237).
    func ratingMoves(club: Int, year season: Int, limit: Int = 5) -> [RatingMove] {
        guard clubs.indices.contains(club) else { return [] }
        var moves: [RatingMove] = []
        for athlete in clubs[club].players {
            let seasons = priorSeasons(athlete.id)
            guard let now = seasons.last(where: { $0.year == season }), now.club == club, let after = now.grade,
                  let before = seasons.last(where: { $0.year == season - 1 })?.grade, before != after else { continue }
            moves.append(RatingMove(player: athlete.id, name: athlete.name, position: athlete.position,
                                    age: athlete.age, before: before, after: after))
        }
        moves.sort { abs($0.change) != abs($1.change) ? abs($0.change) > abs($1.change) : $0.player < $1.player }
        return Array(moves.prefix(max(0, limit)))
    }

    /// A club's leader in passing, rushing and receiving yards, sacks and interceptions for a season, each with
    /// his rank in the league's table for that statistic.
    func clubStatLeaders(club: Int, year season: Int) -> [ClubStatLeader] {
        clubStatLeaders(club: club, year: season, checkingCancellation: {})
    }

    func clubStatLeaders(club: Int, year season: Int,
                         checkingCancellation: () throws -> Void) rethrows -> [ClubStatLeader] {
        let wanted: [(StatGroup, [(StatColumn, String)])] = [
            (.passing, [(.passYards, "Pass yds")]), (.rushing, [(.rushYards, "Rush yds")]),
            (.receiving, [(.receivingYards, "Rec yds")]),
            (.defense, [(.sacks, "Sacks"), (.defensiveInterceptions, "Int")])
        ]
        let snapshot = try seasonStatsSnapshot(season, club: nil, checkingCancellation: checkingCancellation)
        var leaders: [ClubStatLeader] = []
        for (group, columns) in wanted {
            try checkingCancellation()
            let rows = snapshot.rows.filter { group.includes($0.line) }
            let table = Self.statTable(group, rows: rows, games: snapshot.games)
            for (column, title) in columns {
                try checkingCancellation()
                let ranked = table.sorted(by: column, ascending: false)
                guard let index = ranked.firstIndex(where: { $0.clubs.last == club }),
                      (column.value(ranked[index].line) ?? 0) > 0 else { continue }
                leaders.append(ClubStatLeader(column: column, title: title, row: ranked[index], rank: index + 1))
            }
        }
        return leaders
    }
}
