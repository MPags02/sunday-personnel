import Foundation

public struct AdvancePreferences: Equatable, Codable {
    public var starterInjury = true
    public var tradeCalls = true
    public var scoutingUpdates = false
    public init() {}
}

public extension Career {
    /// Finish one week at a time and stop at a decision, deadline or requested destination.
    mutating func advance(to destinationWeek: Int) throws {
        guard let club = userClub else { throw CareerError.chooseJob }
        let end = min(23, max(week + 1, destinationWeek))
        let prefs = advancePreferences ?? AdvancePreferences()
        while week < end && !seasonEnded {
            let starters = Position.allCases.flatMap { clubs[club].depth(at: $0).prefix($0.startingJobs) }
            let available = Set(starters.filter { $0.weeksOut == 0 }.map(\.id))
            try advanceWeek()
            if prefs.starterInjury && clubs[club].players.contains(where: { available.contains($0.id) && $0.weeksOut > 0 }) { break }
            if prefs.tradeCalls && tradeInbox?.isEmpty == false { break }
            if week == 9 || week == 19 { break }
            if prefs.scoutingUpdates && draft?.board.contains(where: { $0.pinned && $0.visits.count < 3 }) == true { break }
        }
    }

    mutating func playPreseason() throws {
        guard let user = userClub, market?.phase == .camp, (campGamesPlayed ?? 0) < 3 else { throw DealError.wrongPhase }
        let offset = 1 + ((year + (campGamesPlayed ?? 0) * 7) % 31)
        let opponent = (user + offset) % 32
        var match = try FootballGame(home: clubs[user], away: clubs[opponent], seed: random.next())
        latestGame = match.finish()
        campGamesPlayed = (campGamesPlayed ?? 0) + 1
        if let game = latestGame {
            for event in game.events {
                guard let id = event.injuredID,
                      let index = clubs[user].players.firstIndex(where: { $0.id == id }) else { continue }
                clubs[user].players[index].weeksOut = event.recoveryWeeks ?? 0
            }
            market?.appendNews("Preseason \(campGamesPlayed ?? 1) · \(clubs[user].name) \(game.homePoints), \(clubs[opponent].name) \(game.awayPoints).")
        }
    }

    mutating func retireGM() {
        guard let club = userClub, staffOffice?.retired == false else { return }
        staffOffice?.jobs.append("\(year) · Retired as GM of \(clubs[club].name).")
        staffOffice?.retired = true
    }
}
