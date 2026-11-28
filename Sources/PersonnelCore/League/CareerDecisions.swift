import Foundation

public struct AdvancePreferences: Equatable, Codable {
    public var starterInjury = true
    public var tradeCalls = true
    public var scoutingUpdates = false
    public init() {}
}

public struct CalendarEvent: Codable, Equatable {
    public enum Subject: String, Codable { case deadline, playoffs, injury, trade, scouting }
    public let subject: Subject
    public let detail: String
    public let playerID: Int?

    init(_ subject: Subject, _ detail: String, player: Int? = nil) {
        self.subject = subject
        self.detail = detail
        self.playerID = player
    }
}

public extension Career {
    /// Finish one week at a time and stop at a decision, deadline or requested destination.
    mutating func advance(to destinationWeek: Int, checkpoint: ((Career) throws -> Void)? = nil) throws {
        guard let club = userClub else { throw CareerError.chooseJob }
        let end = min(23, max(week + 1, destinationWeek))
        let prefs = advancePreferences ?? AdvancePreferences()
        while week < end && !seasonEnded {
            let available = Set(Position.allCases.flatMap { pos in
                clubs[club].depth(at: pos).filter { $0.weeksOut == 0 }.prefix(pos.startingJobs(in: clubs[club].plan)).map(\.id)
            })
            let calls = Set((tradeInbox ?? []).map(\.id))
            try advanceWeek()
            var events: [CalendarEvent] = []
            if week == 9 { events.append(CalendarEvent(.deadline, "The trade deadline falls at the end of this week.")) }
            if week == 19 { events.append(CalendarEvent(.playoffs, "The playoff field is set.")) }
            if prefs.starterInjury {
                for p in clubs[club].players where available.contains(p.id) && p.weeksOut > 0 {
                    events.append(CalendarEvent(.injury, "\(p.position.rawValue) \(p.name) is out for \(p.weeksOut) \(p.weeksOut == 1 ? "week" : "weeks").", player: p.id))
                }
            }
            if prefs.tradeCalls && tradeWindowOpen {
                for call in tradeInbox ?? [] where call.seller == club && !calls.contains(call.id) {
                    let names = clubs[club].players.filter { call.wanted.players.contains($0.id) }.map(\.name)
                    let target = names.isEmpty ? "a trade" : names.joined(separator: ", ")
                    events.append(CalendarEvent(.trade, "\(clubs[call.buyer].name) called about \(target)."))
                }
            }
            if prefs.scoutingUpdates, !seasonEnded, let board = draft, board.remainingVisits > 0,
               let p = board.board.first(where: { prospect in
                   guard prospect.pinned && prospect.teamID == nil else { return false }
                   let role = PlayerRole.preferred(at: prospect.athlete.position, in: clubs[club].plan).name
                   return ScoutMethod.allCases.contains { method in
                       !prospect.visits.contains { $0.method == method && (method != .film || $0.roleName == role) }
                   }
               }) {
                events.append(CalendarEvent(.scouting, "\(board.remainingVisits) scouting visits available. \(p.athlete.name) still has an open question for your scheme.", player: p.id))
            }
            if !events.isEmpty {
                calendarEvents = events
                calendarNotice = events.map(\.detail).joined(separator: "\n")
            }
            try checkpoint?(self)
            if !events.isEmpty { break }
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
                let jobs = position.startingJobs(in: team.plan)
                let backups = Array(depth.dropFirst(jobs))
                // In the opener the top reserves start. The dress rehearsal uses the
                // regular chart. The finale gives the deepest active group its first series.
                let starters: [Athlete]
                switch gameNumber {
                case 1: starters = Array(backups.prefix(jobs))
                case 3: starters = Array(backups.suffix(jobs))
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
