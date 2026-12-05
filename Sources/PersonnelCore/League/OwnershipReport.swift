import Foundation

public extension JobOpening {
    var condition: String { Self.condition(for: targetWins) }

    static func condition(for target: Int) -> String {
        switch target {
        case 12...: return "Reach the conference final"
        case 10...: return "Reach the playoffs"
        case 8...: return "Finish with a winning record"
        default: return "Win \(target) games"
        }
    }
}

extension JobOpening {
    func pressureAfterReview(_ pressure: Int, met: Bool) -> Int { met ? max(0, pressure - 1) : pressure + 1 }

    /// A rival owner also weighs how far the season missed (#396). A season under a .250 record (four wins or fewer in seventeen) counts
    /// twice. A missed target in an 11-win season holds the pressure where it was. The GM's own review keeps one point
    /// a season either way.
    func rivalPressureAfterReview(_ pressure: Int, met: Bool, wins: Int, losses: Int) -> Int {
        guard !met else { return max(0, pressure - 1) }
        let games = wins + losses
        if wins * 4 < games { return pressure + 2 }
        if games > 0 && wins * 8 >= games * 5 { return pressure }
        return pressure + 1
    }
}

public struct OwnershipReport {
    public let target, pressure: String
    public let progress, priorReview: String?
    public var detail: [String] { [progress, pressure, priorReview].compactMap { $0 } }
}

public extension Career {
    func ownershipReport(for id: Int) -> OwnershipReport {
        let office = offices[id]
        let target = "\(personnelYear) target · \(office.condition)"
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
        let table = Standings.table(schedule)
        let row = table[id]
        let games = row.wins + row.losses + row.ties
        let left = 17 - games
        let remainingGames = "\(left) \(left == 1 ? "game" : "games") left"
        let round = schedule.filter { $0.week > 18 && $0.includes(id) }.map(\.week).max() ?? 0
        var status: String
        if market?.phase == .review, let finish = history.last, finish.year == year {
            let result = office.evaluate(wins: row.wins, losses: row.losses, lastPlayoffWeek: round, champion: finish.champion == id)
            status = "\(year) final · \(row.label) · \(result.assessment)"
            let after = userClub == id ? office.pressureAfterReview(balance, met: result.met)
                : office.rivalPressureAfterReview(balance, met: result.met, wins: row.wins, losses: row.losses)
            let atRisk = after >= horizon && !protected
            let decision = atRisk ? "Retention meeting · Dismissal pending" : "Retention meeting · Job secure"
            return OwnershipReport(target: target, pressure: decision, progress: status, priorReview: prior)
        } else if week > 18 {
            let seeded = Standings.seeds(table, conference: id / 16).contains(id)
            let lost = schedule.contains { $0.week > 18 && $0.includes(id) && $0.winner != nil && $0.winner != id }
            let result: String
            if office.targetWins >= 12 && seeded && round < 21 && !lost { result = "Still in title contention" }
            else { result = office.evaluate(wins: row.wins, losses: row.losses, lastPlayoffWeek: max(round, seeded ? 19 : 0), champion: false).assessment }
            status = "\(year) · \(row.label) · \(result)"
        } else if games == 0 { status = "Season has not started" }
        else if office.targetWins < 8 {
            let needed = max(0, office.targetWins - row.wins)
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
