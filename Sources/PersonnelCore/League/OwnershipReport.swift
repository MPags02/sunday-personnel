import Foundation

public extension JobOpening {
    var condition: String { Self.condition(for: targetWins) }

    static func condition(for target: Int, regularSeasonGames: Int = LeagueRules.standardGameCount) -> String {
        switch target {
        case 12...: return "Reach the conference final"
        case 10...: return "Reach the playoffs"
        case 8...: return "Finish with a winning record"
        default:
            let wins = seasonWinTarget(for: target, games: regularSeasonGames)
            return "Win \(wins) \(wins == 1 ? "game" : "games")"
        }
    }
}

extension JobOpening {
    func pressureAfterReview(_ pressure: Int, met: Bool) -> Int { met ? max(0, pressure - 1) : pressure + 1 }
}

public struct OwnershipReport {
    public let target, pressure: String
    public let progress, priorReview: String?
    public var detail: [String] { [progress, pressure, priorReview].compactMap { $0 } }
}

public extension Career {
    func ownershipReport(for id: Int) -> OwnershipReport {
        let office = offices[id]
        let condition = JobOpening.condition(for: office.targetWins, regularSeasonGames: regularSeasonGames)
        let target = "\(personnelYear) target · \(condition)"
        let balance = staffOffice?.pressure[id] ?? 0
        let protected = userClub == id && isJobSecure
        let horizon = reviewHorizon(for: id)
        let remaining = horizon - balance
        let pressure: String
        if protected { pressure = "Job security guaranteed" }
        else if remaining <= 0 { pressure = "Dismissal threshold reached" }
        else if remaining == 1 { pressure = "One more missed target risks dismissal" }
        else { pressure = "\(remaining) more missed targets risk dismissal" }
        let isSpring = market?.phase.preparesNextSeason == true
        let prior = office.lastReview.map { "\(isSpring ? year : year - 1) club review · " + $0 }
        guard !isSpring else {
            return OwnershipReport(target: target, pressure: pressure, progress: nil, priorReview: prior)
        }
        let table = standings
        let row = table[id]
        let games = row.wins + row.losses + row.ties
        let left = regularSeasonGames - games
        let remainingGames = "\(left) \(left == 1 ? "game" : "games") left"
        let round = schedule.filter { $0.week >= firstPlayoffWeek && $0.includes(id) }.map(\.week).max() ?? 0
        var status: String
        if market?.phase == .review, let finish = history.last, finish.year == year {
            let result = office.evaluate(wins: row.wins, losses: row.losses, lastPlayoffWeek: round, champion: finish.champion == id,
                                         regularSeasonGames: regularSeasonGames, regularSeasonWeeks: regularSeasonWeeks)
            status = "\(year) final · \(row.label) · \(result.assessment)"
            let atRisk = office.pressureAfterReview(balance, met: result.met) >= horizon && !protected
            let decision = atRisk ? "Retention meeting · Dismissal pending" : "Retention meeting · Job secure"
            return OwnershipReport(target: target, pressure: decision, progress: status, priorReview: prior)
        } else if week >= firstPlayoffWeek {
            let seeded = Standings.seeds(table, conference: id / 16).contains(id)
            let lost = schedule.contains { $0.week >= firstPlayoffWeek && $0.includes(id) && $0.winner != nil && $0.winner != id }
            let result: String
            if office.targetWins >= 12 && seeded && round < championshipWeek - 1 && !lost {
                result = "Still in title contention"
            } else {
                result = office.evaluate(wins: row.wins, losses: row.losses,
                                         lastPlayoffWeek: max(round, seeded ? firstPlayoffWeek : 0), champion: false,
                                         regularSeasonGames: regularSeasonGames, regularSeasonWeeks: regularSeasonWeeks).assessment
            }
            status = "\(year) · \(row.label) · \(result)"
        } else if games == 0 { status = "Season has not started" }
        else if office.targetWins < 8 {
            let needed = max(0, JobOpening.seasonWinTarget(for: office.targetWins, games: regularSeasonGames) - row.wins)
            let progress = needed == 0 ? "Win target met" : "\(needed) more \(needed == 1 ? "win" : "wins") needed"
            status = "\(row.label) · \(progress) · \(remainingGames)"
        } else if office.targetWins >= 10 {
            let seed = Standings.seeds(table, conference: id / 16).firstIndex(of: id)
            let position = seed.map { "Currently #\($0 + 1) in the playoff field" } ?? "Outside current playoff field"
            status = "\(row.label) · \(position) · \(remainingGames)"
        } else {
            let progress = row.wins > row.losses + left ? "Winning record secured" :
                (row.wins + left <= row.losses ? "Winning record out of reach" : remainingGames)
            status = "\(row.label) · \(progress)"
        }
        return OwnershipReport(target: target, pressure: pressure, progress: status, priorReview: prior)
    }
}
