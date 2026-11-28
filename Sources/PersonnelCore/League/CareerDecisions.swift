import Foundation

public struct AdvancePreferences: Equatable, Codable {
    public var starterInjury = true
    public var tradeCalls = true
    public var scoutingUpdates = false
    public init() {}
}

public extension Career {
    /// Finish one week at a time and stop at a decision, deadline or requested destination.
    mutating func advance(to destinationWeek: Int, checkpoint: ((Career) throws -> Void)? = nil) throws {
        guard let club = userClub else { throw CareerError.chooseJob }
        let end = min(23, max(week + 1, destinationWeek))
        let prefs = advancePreferences ?? AdvancePreferences()
        while week < end && !seasonEnded {
            let starters = Position.allCases.flatMap { clubs[club].depth(at: $0).prefix($0.startingJobs) }
            let available = Set(starters.filter { $0.weeksOut == 0 }.map(\.id))
            try advanceWeek()
            if week == 9 { calendarNotice = "The trade deadline falls at the end of this week." }
            else if week == 19 { calendarNotice = "The playoff field is set." }
            else if prefs.starterInjury, let injured = clubs[club].players.first(where: { available.contains($0.id) && $0.weeksOut > 0 }) {
                calendarNotice = "\(injured.name) is out for \(injured.weeksOut) week(s). Review your depth chart."
            } else if prefs.tradeCalls && tradeInbox?.isEmpty == false { calendarNotice = "A rival made an offer. Review the trade desk." }
            else if prefs.scoutingUpdates && draft?.board.contains(where: { $0.pinned && $0.visits.count < 3 }) == true {
                calendarNotice = "Scouting time is available for the pinned players on your board."
            }
            try checkpoint?(self)
            if calendarNotice != nil { break }
        }
    }

    mutating func playPreseason() throws {
        guard let user = userClub, market?.phase == .camp, (campGamesPlayed ?? 0) < 3 else { throw DealError.wrongPhase }
        var next = self
        try next.playCampWeek(user)
        self = next
    }

    private mutating func playCampWeek(_ user: Int) throws {
        let gameNumber = (campGamesPlayed ?? 0) + 1
        func campTeam(_ id: Int) -> GameClub {
            var team = clubs[id]
            for position in Position.allCases {
                let depth = team.depth(at: position).filter { $0.weeksOut == 0 }
                let backups = Array(depth.dropFirst(position.startingJobs))
                // In the opener the top reserves start. The dress rehearsal uses the
                // regular chart. The finale gives the deepest active group its first series.
                let starters: [Athlete]
                switch gameNumber {
                case 1: starters = Array(backups.prefix(position.startingJobs))
                case 3: starters = Array(backups.suffix(position.startingJobs))
                default: starters = []
                }
                for p in starters.reversed() { team.move(p.id, to: 0) }
            }
            return team
        }
        campGamesPlayed = gameNumber
        if preseasonStatistics == nil { preseasonStatistics = [:] }
        var injuries: [Int: Int] = [:]
        for western in 0..<16 {
            let eastern = 16 + (western + year + (gameNumber - 1) * 7) % 16
            let westernHome = (western + gameNumber + year).isMultiple(of: 2)
            let home = campTeam(westernHome ? western : eastern)
            let away = campTeam(westernHome ? eastern : western)
            var match = try FootballGame(home: home, away: away, seed: random.next())
            let game = match.finish()
            for (id, line) in game.players { preseasonStatistics?[id, default: PlayerLine()].add(line) }
            for event in game.events {
                guard let id = event.injuredID else { continue }
                recordInjury(event, home: home.id, away: away.id, preseason: true)
                injuries[id] = event.recoveryWeeks ?? 0
            }
            if home.id == user || away.id == user {
                latestGame = game
                market?.appendNews("Preseason \(gameNumber) · \(home.name) \(game.homePoints), \(away.name) \(game.awayPoints).")
            }
        }
        updateAvailability(injuries)
    }

    mutating func retireGM() {
        guard let club = userClub, staffOffice?.retired == false else { return }
        staffOffice?.jobs.append("\(year) · Retired as GM of \(clubs[club].name).")
        staffOffice?.retired = true
    }
}
