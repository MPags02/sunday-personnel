public enum PlayedFixture: Codable, Equatable {
    case scheduled(year: Int, week: Int, fixture: Int)
    case preseason(year: Int, number: Int)

    public var label: String { label(regularSeasonWeeks: LeagueRules.standardSeasonWeeks) }

    public func label(regularSeasonWeeks: Int) -> String {
        switch self {
        case let .scheduled(year, week, _): return "\(year) · \(Career.weekName(week, regularSeasonWeeks: regularSeasonWeeks))"
        case let .preseason(year, number): return "\(year) · Preseason \(number)"
        }
    }
}

public extension GameRecord {
    var periodLabel: String { periodLabel(regularSeasonWeeks: LeagueRules.standardSeasonWeeks) }

    func periodLabel(regularSeasonWeeks: Int) -> String {
        playedFixture?.label(regularSeasonWeeks: regularSeasonWeeks) ?? "Game date unrecorded"
    }
}

extension Career {
    static func preseasonClubs(western: Int, season: Int, game: Int) -> (home: Int, away: Int) {
        let prior = season - 1
        let eastern = 16 + (western + prior + (game - 1) * 7) % 16
        return (western + game + prior).isMultiple(of: 2) ? (western, eastern) : (eastern, western)
    }

    mutating func restoreLatestFixture() {
        guard let game = latestGame, game.final, game.playedFixture == nil else { return }
        let fixture = recoverFixture(for: game)
        latestGame?.playedFixture = fixture
    }

    private func recoverFixture(for game: GameRecord) -> PlayedFixture? {
        let western = min(game.homeID, game.awayID)
        let possibleCamp = market?.phase == .camp && campGamesPlayed != 0
        if possibleCamp, (0..<16).contains(western), let team = userClub, [game.homeID, game.awayID].contains(team) {
            let numbers: [Int]
            if let number = campGamesPlayed { numbers = (1...3).contains(number) ? [number] : [] }
            else { numbers = preseasonStatistics?.isEmpty == false ? [1, 2, 3] : [] }
            let played = numbers.filter {
                let pair = Self.preseasonClubs(western: western, season: year + 1, game: $0)
                return pair.home == game.homeID && pair.away == game.awayID
            }
            if played.count == 1 { return .preseason(year: year + 1, number: played[0]) }
        }

        // The same two clubs can repeat a score. Saved plays distinguish their actual fixture.
        let archive = (filmArchive ?? []).filter { entry in
            entry.home == game.homeID && entry.away == game.awayID &&
                entry.homePoints == game.homePoints && entry.awayPoints == game.awayPoints &&
                !entry.plays.isEmpty && entry.plays.allSatisfy { game.events.contains($0) }
        }
        if archive.count == 1 {
            let entry = archive[0]
            return .scheduled(year: entry.year, week: entry.week, fixture: entry.fixture)
        }
        guard archive.isEmpty && !possibleCamp else { return nil }
        let matches = schedule.filter {
            $0.home == game.homeID && $0.away == game.awayID && $0.homeScore == game.homePoints && $0.awayScore == game.awayPoints
        }
        guard matches.count == 1 else { return nil }
        return .scheduled(year: year, week: matches[0].week, fixture: matches[0].id)
    }
}
