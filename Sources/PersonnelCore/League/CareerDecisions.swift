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
            if let deadline = tradeDeadlineNotice { events.append(CalendarEvent(.deadline, deadline)) }
            if week == 19 {
                let field = PlayoffPicture(schedule: schedule, conference: club / 16)
                let status = field.status(for: club, entering: week) { clubs[$0].name }
                events.append(CalendarEvent(.playoffs, "Playoff field set · \(status)"))
            }
            // A clinch, an elimination and each of the club's playoff games stop the calendar too (#514).
            if let news = playoffNews(for: club) ?? playoffRoundNews(for: club) { events.append(CalendarEvent(.playoffs, news)) }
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
                   let role = prospect.evaluationRole(in: clubs[club].plan).name
                   return prospect.scoutingAssignments.contains { assignment in
                       assignment.method != .film || assignment.roleName == role
                   }
               }) {
                let role = p.evaluationRole(in: clubs[club].plan).name
                events.append(CalendarEvent(.scouting, "\(board.visitsLabel) available. \(p.athlete.name) · \(role).", player: p.id))
            }
            if !events.isEmpty {
                calendarEvents = events
                calendarNotice = events.map(\.detail).joined(separator: "\n")
            }
            try checkpoint?(self)
            if !events.isEmpty { break }
        }
    }

    var completedPreseasonGames: Int {
        if let count = campGamesPlayed { return min(MedicalCalendar.exhibitions, max(0, count)) }
        if case let .preseason(season, number)? = latestGame?.playedFixture,
           season == year + 1, (1...MedicalCalendar.exhibitions).contains(number) { return number }
        return 0
    }

    var remainingPreseasonGames: Int {
        guard market?.phase == .camp else { return 0 }
        return MedicalCalendar.exhibitions - completedPreseasonGames
    }

    var campFastForward: (title: String, reviewRoster: Bool)? {
        guard let user = userClub, market?.phase == .camp else { return nil }
        let active = clubs[user].players.count
        guard remainingPreseasonGames > 0 else { return active == 53 ? ("Start next season", false) : nil }
        if active == 53 { return ("Sim to opening day", false) }
        return (active > 53 ? "Sim to cutdown" : "Sim to roster review", true)
    }

    mutating func playPreseason() throws {
        guard let user = userClub, remainingPreseasonGames > 0 else { throw DealError.wrongPhase }
        var next = self
        try next.playCampWeek(user)
        self = next
    }

    mutating func finishPreseason() throws {
        guard let user = userClub, market?.phase == .camp else { throw DealError.wrongPhase }
        var next = self
        try next.playRemainingExhibitions(for: user)
        self = next
    }

    internal mutating func playRemainingExhibitions(for user: Int?) throws {
        while remainingPreseasonGames > 0 { try playCampWeek(user) }
    }

    private mutating func playCampWeek(_ user: Int?) throws {
        let gameNumber = completedPreseasonGames + 1
        try settleCampRecruitment(before: gameNumber)
        if gameNumber == 2 { answerRivalHoldouts() }
        let holdouts = chargeMissedExhibition()
        func campTeam(_ id: Int) -> GameClub {
            var team = clubs[id]
            for id in holdouts where team.players.contains(where: { $0.id == id }) {
                team.players.removeAll { $0.id == id }
                team.vacateReturns(id)
            }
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
        // Padded camp practices before each exhibition, the longest stretch before the first (#332).
        for club in clubs.indices { _ = practiceWeek(for: club, intensity: gameNumber == 1 ? 2.5 : 1, camp: true) }
        if preseasonStatistics == nil { preseasonStatistics = [:] }
        var injuries: [Int: Int] = [:]
        for western in 0..<16 {
            let pair = Self.preseasonClubs(western: western, season: year + 1, game: gameNumber)
            var home = campTeam(pair.home)
            var away = campTeam(pair.away)
            home.plan.opponentRead = opponentRead(by: home.id, of: away)
            away.plan.opponentRead = opponentRead(by: away.id, of: home)
            var match = try FootballGame(home: home, away: away, seed: random.next(), roof: StadiumRoof.of(club: pair.home))
            var game = match.finish()
            game.playedFixture = .preseason(year: year + 1, number: gameNumber)
            for (id, line) in game.players { preseasonStatistics?[id, default: PlayerLine()].add(line) }
            for (kicker, kicks) in game.fieldGoalsByKicker {
                var total = preseasonStatistics?[kicker]?.campFieldGoals ?? CampFieldGoals()
                total.add(kicks)
                preseasonStatistics?[kicker]?.campFieldGoals = total
            }
            for event in game.events {
                guard let id = event.injuredID else { continue }
                recordInjury(event, home: home.id, away: away.id, preseason: true, game: game)
                injuries[id] = event.recoveryWeeks ?? 0
            }
            if home.id == user || away.id == user {
                latestGame = game
                market?.appendNews("Preseason \(gameNumber) · \(home.name) \(game.homePoints), \(away.name) \(game.awayPoints).")
            }
        }
        practiceInstalledSchemes(for: Array(clubs.indices))
        updateAvailability(injuries)
    }

    mutating func retireGM() {
        guard let club = userClub, staffOffice?.retired == false else { return }
        let entry = retirementEntry(for: club, in: personnelYear)
        staffOffice?.jobs.append(entry)
        staffOffice?.retired = true
    }

    private func retirementEntry(for club: Int, in year: Int) -> String {
        "\(year) · Retired as GM of \(clubs[club].name)."
    }

    internal mutating func restoreSpringRetirementDate() {
        // A retired career freezes the calendar at the moment the GM left.
        guard personnelYear != year, let club = userClub, staffOffice?.retired == true,
              let last = staffOffice?.jobs.indices.last,
              staffOffice?.jobs[last] == retirementEntry(for: club, in: year) else { return }
        let entry = retirementEntry(for: club, in: personnelYear)
        staffOffice?.jobs[last] = entry
    }
}
