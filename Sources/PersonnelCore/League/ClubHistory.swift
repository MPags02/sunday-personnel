import Foundation

public struct ClubSeasonHistory: Identifiable, Equatable {
    public let year: Int
    public let standing: TeamStanding
    public let divisionFinish: Int
    public let seed: Int?
    public let result: String
    public let coach: String?
    public var id: Int { year }
}

public struct ClubAwardWinner: Identifiable, Equatable {
    public let year: Int
    public let award: String
    public let player: Int
    public let name: String
    public var id: String { "\(year)-\(award)-\(player)" }
}

public extension Career {
    /// How a club's season ended. Playoff rounds come from the results on file.
    func playoffResult(for club: Int, in season: SeasonFinish) -> (seed: Int?, result: String) {
        playoffResult(for: club, in: season, games: recordedPlayoffGames(in: season.year))
    }

    private func playoffResult(for club: Int, in season: SeasonFinish,
                               games: @autoclosure () -> [RecordedPlayoffGame]) -> (seed: Int?, result: String) {
        let seeds = Standings.seeds(season.standings, conference: club / 16)
        let seed = seeds.firstIndex(of: club).map { $0 + 1 }
        if season.champion == club { return (seed, "Won the championship") }
        if season.runnerUp == club { return (seed, "Lost in the championship") }
        guard seed != nil else { return (nil, "Missed the playoffs") }
        if let loss = games().lazy.map(\.result).first(where: { game in
            guard game.home == club || game.away == club else { return false }
            let own = game.home == club ? game.homePoints : game.awayPoints
            let other = game.home == club ? game.awayPoints : game.homePoints
            return own < other
        }) {
            return (seed, "Lost in the " + Career.weekName(loss.week).lowercased())
        }
        return (seed, "Made the playoffs")
    }

    /// Season-by-season record for a club, newest first.
    func clubSeasonHistory(_ club: Int) -> [ClubSeasonHistory] {
        clubSeasonHistory(club, seasons: history, playoffs: recordedPlayoffGames(in: Set(history.map(\.year))))
    }

    internal func clubSeasonHistory(_ club: Int, seasons: [SeasonFinish],
                                    playoffs: [Int: [RecordedPlayoffGame]]) -> [ClubSeasonHistory] {
        seasons.reversed().compactMap { season in
            guard let standing = season.standings.first(where: { $0.id == club }) else { return nil }
            let division = Standings.ranked(season.standings.filter { $0.id / 4 == club / 4 }, table: season.standings)
            let finish = (division.firstIndex { $0.id == club } ?? 0) + 1
            let (seed, result) = playoffResult(for: club, in: season, games: playoffs[season.year] ?? [])
            return ClubSeasonHistory(year: season.year, standing: standing, divisionFinish: finish, seed: seed, result: result,
                                     coach: season.headCoaches?[club]?.name)
        }
    }

    func clubChampionships(_ club: Int) -> [Int] {
        history.filter { $0.champion == club }.map(\.year)
    }

    /// League awards and first-team All-Pro spots won while playing for the club, newest first.
    func clubAwardWinners(_ club: Int) -> [ClubAwardWinner] {
        clubAwardWinners(club, checkingCancellation: {})
    }

    func clubAwardWinners(_ club: Int, checkingCancellation: () throws -> Void) rethrows -> [ClubAwardWinner] {
        try checkingCancellation()
        var winners: [ClubAwardWinner] = []
        var yearsByPlayer: [Int: Set<Int>] = [:]
        func memberYears(_ player: Int) -> Set<Int> {
            if let years = yearsByPlayer[player] { return years }
            var seen: Set<Int> = []
            var years: Set<Int> = []
            for row in priorSeasons(player).reversed() where seen.insert(row.year).inserted {
                if row.splits?.keys.contains(club) ?? (row.club == club) { years.insert(row.year) }
            }
            yearsByPlayer[player] = years
            return years
        }

        for award in honors ?? [] {
            for win in award.recipients where win.player >= 0 {
                try checkingCancellation()
                if memberYears(win.player).contains(award.year) {
                    winners.append(ClubAwardWinner(year: award.year, award: win.award, player: win.player, name: win.name))
                }
            }
        }
        for season in try honorSeasons(checkingCancellation: checkingCancellation) {
            guard let roll = try honorRoll(year: season, checkingCancellation: checkingCancellation) else { continue }
            for pick in roll.firstTeam where pick.club == club {
                winners.append(ClubAwardWinner(year: season, award: "First-team All-Pro · \(pick.slot.rawValue)",
                                               player: pick.player, name: pick.name))
            }
        }
        try checkingCancellation()
        return winners.sorted { $0.year == $1.year ? $0.award < $1.award : $0.year > $1.year }
    }

    /// Hall of Famers with at least one recorded season at the club.
    func clubHallOfFamers(_ club: Int) -> [HallOfFameCandidate] {
        clubHallOfFamers(club, checkingCancellation: {})
    }

    func clubHallOfFamers(_ club: Int, checkingCancellation: () throws -> Void) rethrows -> [HallOfFameCandidate] {
        try checkingCancellation()
        return try hallOfFamers.filter { member in
            try checkingCancellation()
            return priorSeasons(member.player).contains { row in
                row.splits?.keys.contains(club) ?? (row.club == club)
            }
        }
    }

}
