import Foundation

public enum CareerError: String, Error, LocalizedError {
    case chooseJob = "Accept a job to take charge of a club."
    case noVacancy = "This club has no open GM position."
    case seasonFinished = "This season has ended."
    case incompletePlayoffs = "The playoff round is incomplete."
    public var errorDescription: String? { rawValue }
}

public struct JobOpening: Identifiable, Codable, Equatable {
    public let id: Int
    public var lastWins, targetWins, patience: Int
    public var reason, coach: String
    public var lastReview: String?
    var reviewedTargetWins: Int?
    var nextTargetAdjustment: Int?
    public var mandate: String {
        switch targetWins {
        case 12...: return "Contend for the title"
        case 10...: return "Reach the playoffs"
        case 8...: return "Finish with a winning record"
        default: return "Build a competitive roster"
        }
    }

    public func evaluate(wins: Int, losses: Int, lastPlayoffWeek: Int, champion: Bool,
                         regularSeasonGames: Int = LeagueRules.standardGameCount,
                         regularSeasonWeeks: Int = LeagueRules.standardSeasonWeeks) -> (met: Bool, assessment: String) {
        if champion { return (true, "Won the championship.") }
        switch targetWins {
        case 12...:
            if lastPlayoffWeek >= regularSeasonWeeks + 3 { return (true, "Reached the conference final or better.") }
            return (false, "Missed the conference final.")
        case 10...:
            return lastPlayoffWeek > regularSeasonWeeks ? (true, "Earned a playoff berth.") : (false, "Missed the playoffs.")
        case 8...:
            return wins > losses ? (true, "Finished with a winning record.") : (false, "Finished without a winning record.")
        default:
            let target = Self.seasonWinTarget(for: targetWins, games: regularSeasonGames)
            return (wins >= target, "Won \(wins) \(wins == 1 ? "game" : "games") against an ownership target of \(target).")
        }
    }

    /// The ownership tiers use a 17-game scale. A concrete win target uses this league's calendar.
    static func seasonWinTarget(for target: Int, games: Int) -> Int {
        (target * games + LeagueRules.standardGameCount / 2) / LeagueRules.standardGameCount
    }

    static func ownershipTier(wins: Int, games: Int) -> Int {
        (wins * LeagueRules.standardGameCount + games / 2) / games
    }
}

public struct SeasonFinish: Identifiable, Codable, Equatable {
    public var id: Int { year }
    public let year, champion, runnerUp: Int
    public let standings: [TeamStanding]
    var beforeFirstAppointment: Bool?
    /// Each club's head coach when the season ended. Seasons closed before this was kept have none.
    public var headCoaches: [Int: CoachOfRecord]?
}

public struct CoachOfRecord: Codable, Equatable {
    public let id: Int
    public let name: String
}

public enum CareerDifficulty: String, Codable, CaseIterable, Sendable {
    case relaxed, standard, challenging

    public var name: String { rawValue.capitalized }

    public var summary: String {
        switch self {
        case .relaxed: return "Narrower scouting ranges and more time to meet owner targets."
        case .standard: return "Standard scouting ranges and owner review horizons."
        case .challenging: return "Wider scouting ranges and less time to meet owner targets."
        }
    }

    var scoutingRangeScale: Double {
        switch self {
        case .relaxed: return 0.75
        case .standard: return 1
        case .challenging: return 1.5
        }
    }

    func reviewHorizon(_ seasons: Int) -> Int {
        switch self {
        case .relaxed: return seasons + 1
        case .standard: return seasons
        case .challenging: return max(1, seasons - 1)
        }
    }
}

public struct CareerSettings: Codable, Equatable, Sendable {
    public var difficulty: CareerDifficulty
    public var sandbox: Bool

    public init(difficulty: CareerDifficulty = .standard, sandbox: Bool = false) {
        self.difficulty = difficulty
        self.sandbox = sandbox
    }

    public var label: String { sandbox ? "\(difficulty.name) · Sandbox" : difficulty.name }
}

public struct Career: Codable, Equatable, Identifiable {
    public var id: UUID
    public var clubs: [GameClub]
    public var offices: [JobOpening]
    public var openings: [Int]
    public var userClub: Int?
    public var year: Int
    public var week: Int
    public var schedule: [Fixture]
    public var history: [SeasonFinish]
    public var latestGame: GameRecord?
    public var statistics: [Int: PlayerLine]
    /// What film a player of each read produces at each position, refit when film changes (#369). Not set in older saves.
    public var filmBaselines: FilmBaselines?
    public var market: LeagueMarket?
    public var draft: DraftOffice?
    public var pickRights: [PickRight]?
    public var draftArchive: [Int: Prospect]?
    var rookieOptionTrackingYear: Int?
    var rookieOptionSnaps: [Int: [Int: RookieOptionSnaps]]?
    public var retirees: [RetiredPlayer]?
    public var emergencyID: Int?
    public var tradeInbox: [TradeProposal]?
    var lastTradeArrival: TradeArrivalRecord?
    public var staffOffice: StaffOffice?
    @PlayerHistoryArchive public var playerHistory: [Int: [PlayerSeason]]? = nil
    var historyArchive: PlayerHistoryArchive {
        get { _playerHistory }
        set { _playerHistory = newValue }
    }
    public var honors: [LeagueHonors]?
    /// All-Pro and Pro Bowl teams. Saves made before them rebuild each season from its archived lines.
    public var honorRolls: [SeasonHonorRoll]?
    /// Hall of Fame classes, one vote each season. Saves made before the Hall of Fame start voting at their next season end.
    public var hallOfFame: [HallOfFameClass]?
    public var advancePreferences: AdvancePreferences?
    public var calendarNotice: String?
    public var calendarEvents: [CalendarEvent]?
    public var campGamesPlayed: Int?
    public var preseasonStatistics: [Int: PlayerLine]?
    var lastExhibitionWork: [Int: ExhibitionFile]?
    public var campProtected: Set<Int>?
    public var openingDepthReports: [Int: [OpeningDepthDecision]]?
    public var teamStatistics: [Int: [Int: PlayerLine]]?
    public var filmArchive: [FilmEntry]?
    /// Each offense's charted run and pass calls this season and last. Saves made before it have none.
    var callFilm: [Int: OffensiveCallFilm]?
    var otherPlayoffBooks: [PlayoffGameBook]?
    var leagueGameStats: [LeagueGameStats]?
    /// Each rival staff's division practice read on its healthy passers, kept until its offensive starters change.
    /// Saves made before it rebuild the read at their next quarterback review.
    var rivalPracticeReads: [Int: RivalPracticeRead]?
    var leagueGameSeasons: [Int: ArchivedLeagueGames]?
    @MedicalReportArchive public var injuriesByPlayer: [Int: [InjuryRecord]]?
    var medicalArchive: MedicalReportArchive {
        get { _injuriesByPlayer }
        _modify { yield &_injuriesByPlayer }
    }
    // Weekly between-teams checks after each season closes. Older saves have none.
    public var unsignedSeasons: UnsignedSeasonArchive?
    var seasonInstruction: SeasonInstruction?
    var developmentSeed: UInt64?
    /// Offseason work held back for training camp (#267). Older saves have none: their full year already applied.
    var campWork: [Int: CampWork]?
    /// The GM's latest training camp report. Older saves have none.
    public var campReport: CampReport?
    /// What the season's development checkpoints added, taken back when the offseason opens (#268). Older saves have none.
    var inSeasonGains: [Int: Skills]?
    /// The GM's latest in-season development update. Older saves have none.
    public var developmentUpdate: DevelopmentUpdate?
    /// League editor changes (#279). Older and unedited careers have none.
    public internal(set) var editorLog: EditorLog?
    /// Saved only for careers with a nonstandard schedule.
    private var customGameCount: Int?
    public var random: RandomSource
    public private(set) var creationSettings: CareerSettings?
    public var effectiveSettings: CareerSettings { creationSettings ?? CareerSettings() }
    public var isJobSecure: Bool { effectiveSettings.sandbox || staffOffice?.secureJob == true }
    public var regularSeasonGames: Int { customGameCount ?? LeagueRules.standardGameCount }
    public var regularSeasonWeeks: Int { customGameCount ?? LeagueRules.standardSeasonWeeks }
    public var firstPlayoffWeek: Int { regularSeasonWeeks + 1 }
    public var championshipWeek: Int { regularSeasonWeeks + 4 }
    public var seasonReviewWeek: Int { championshipWeek + 1 }
    public var seasonEnded: Bool { week > championshipWeek }
    public var standings: [TeamStanding] { Standings.table(schedule, through: regularSeasonWeeks) }
    public var playoffPreviewWeek: Int { regularSeasonWeeks - max(1, regularSeasonWeeks / 6) }

    public func playoffPicture(conference: Int) -> PlayoffPicture {
        PlayoffPicture(schedule: schedule, conference: conference, regularSeasonWeeks: regularSeasonWeeks)
    }

    /// The league's active roster limit: 53 unless a custom league set its own (#279).
    public var activeRosterLimit: Int { market?.activeLimit ?? LeagueMarket.standardActiveRoster }

    /// The horizon a human GM would have if hired by this owner.
    public func humanReviewHorizon(for club: Int) -> Int {
        effectiveSettings.difficulty.reviewHorizon(offices[club].patience)
    }

    func reviewHorizon(for club: Int) -> Int {
        club == userClub ? humanReviewHorizon(for: club) : offices[club].patience
    }

    func scoutingRangeScale(for observer: Int?) -> Double {
        guard let observer, observer == userClub else { return 1 }
        return effectiveSettings.difficulty.scoutingRangeScale
    }

    public static let names = [
        "Lake City Herons", "Iron Harbor Riveters", "Cedar Falls Elk", "Fox River Pilots",
        "Atlantic Reach Sailors", "Port Union Beacons", "Eastgate Foxes", "Granite Coast Breakers",
        "Bayou Port Egrets", "Cypress City Kings", "Gulf Landing Skippers", "Magnolia Forge",
        "Red Mesa Bighorns", "Silver Basin Comets", "Sun Valley Kestrels", "High Desert Owls",
        "North Sound Orcas", "Rain City Cedars", "Cascade Ridge Stags", "Columbia Narrows",
        "Prairie City Bison", "Flint Hills Copperheads", "Big Bend Rooks", "Mill Creek Foundry",
        "Blue Ridge Lanterns", "Piedmont Copperwings", "Tidewater Ospreys", "Laurel City Swifts",
        "Golden Gate Seals", "Pacific Point Terns", "Redwood City Lynx", "Channel Bay Otters"
    ]

    public init(seed: UInt64, year: Int = 2026, id: UUID = UUID(), settings: CareerSettings? = nil,
                rules: LeagueRules = .standard) {
        let rules = rules.clamped
        self.id = id
        creationSettings = settings
        self.year = year
        customGameCount = rules.customGameCount
        developmentSeed = seed
        var rng = RandomSource(seed: seed)
        var usedNames = Set<String>()
        var clubs = Self.names.enumerated().map { index, name in
            RosterFactory.club(id: index, name: name, firstPlayerID: index * 100 + 1, random: &rng, usedNames: &usedNames)
        }
        Self.fitGeneratedRosters(&clubs, to: rules.activeRoster, seed: seed)
        self.clubs = clubs
        // Generate a prior league table for the job market before the new GM arrives.
        // Assign the historical results to the same matchups regardless of bye dates.
        var prior = CalendarMaker.regularSeason(year: year - 1, finish: Array(0..<32),
                                               gamesPerClub: rules.regularSeasonGames).sorted { $0.id < $1.id }
        let strength = clubs.map { club in
            let leaders = Position.allCases.compactMap { club.depth(at: $0).first?.grade }
            return leaders.reduce(0,+) / leaders.count
        }
        for index in prior.indices {
            let difference = strength[prior[index].home] - strength[prior[index].away]
            let homeWon = rng.unit() < chance(0.53 + Double(difference) * 0.035)
            prior[index].homeScore = homeWon ? 1 : 0
            prior[index].awayScore = homeWon ? 0 : 1
        }
        let lastYear = Standings.table(prior, through: rules.regularSeasonWeeks)
        let causes = ["The previous GM retired.", "Ownership changed direction after the season.",
                      "The previous GM left for another club.", "Extension talks split the front office."]
        offices = lastYear.map { row in
            let tier = JobOpening.ownershipTier(wins: row.wins, games: rules.regularSeasonGames)
            return JobOpening(id: row.id, lastWins: row.wins, targetWins: min(13, max(5, tier + rng.integer(-1...3))),
                              patience: rng.integer(1...4), reason: causes[rng.integer(0...3)], coach: RosterFactory.name(using: &rng))
        }
        let byExpectation = offices.sorted {
            if $0.targetWins != $1.targetWins { return $0.targetWins < $1.targetWins }
            return $0.id < $1.id
        }
        openings = [byExpectation[rng.integer(0...8)].id, byExpectation[rng.integer(11...20)].id,
                    byExpectation[rng.integer(23...31)].id]
        schedule = CalendarMaker.regularSeason(year: year, finish: Self.divisionFinish(lastYear),
                                               gamesPerClub: rules.regularSeasonGames)
        userClub = nil
        week = 1
        history = []
        statistics = [:]
        random = rng
        prepareManagement(rules: rules)
        market?.recordedFromOpening = true
        inheritRecentDeals()
        assignCeilings()
    }

    static func divisionFinish(_ table: [TeamStanding]) -> [Int] {
        (0..<8).flatMap { division in Standings.ranked(table.filter { $0.id / 4 == division }, table: table).map(\.id) }
    }

    /// Builds the league the GM will inherit. Clubs manage their own rosters through the preceding cutdown.
    /// A custom league's rules (#279) apply from the first generated season; standard rules build the same league as before.
    public static func firstAppointment(seed: UInt64, year: Int = 2026, id: UUID = UUID(),
                                        settings: CareerSettings = CareerSettings(),
                                        rules: LeagueRules = .standard) throws -> Career {
        var league = Career(seed: seed, year: year - 1, id: id, rules: rules.clamped)
        // These incumbents plan to leave after their final offseason, regardless of their team's finish.
        let succession = zip(league.openings, [
            "The previous GM retired after running the draft.",
            "The previous GM finished the offseason and declined a new contract.",
            "The incumbent accepted a senior advisory role after camp."
        ])
        while !league.seasonEnded { try league.playWeek() }
        league.history[0].beforeFirstAppointment = true
        try league.openRetention()
        var vacancies = Set(league.openings)
        for (club, reason) in succession where vacancies.insert(club).inserted {
            league.offices[club].reason = reason
        }
        try league.openFreeAgency()
        for _ in 0..<6 { try league.resolveMarketRound(settlingWaivers: true) }
        try league.beginDraft()
        try league.rollCalendar()
        let ranked = vacancies.sorted { a, b in
            let left = league.offices[a].targetWins, right = league.offices[b].targetWins
            return left == right ? a < b : left < right
        }
        league.openings = (0..<3).map { tier in
            let first = tier * ranked.count / 3
            let last = (tier + 1) * ranked.count / 3 - 1
            return ranked[league.random.integer(first...last)]
        }
        league.creationSettings = settings
        return league
    }

    public mutating func acceptJob(_ id: Int) throws {
        guard userClub == nil, openings.contains(id) else { throw CareerError.noVacancy }
        changeScoutingOffice(to: id, previous: draft.flatMap { previousScoutingClub(for: $0.year) })
        userClub = id
        lastTradeArrival = nil
        latestGame = nil
        openings = []
        let appointment = "\(personnelYear) · Hired by \(clubs[id].name)."
        staffOffice?.pressure[id] = 0
        staffOffice?.jobs.append(appointment)
    }

    public func matchup(for id: Int) -> Fixture? {
        schedule.first { $0.week == week && $0.includes(id) }
    }

    public var weekName: String { weekName(for: week) }
    public var personnelYear: Int { year + (market?.phase.preparesNextSeason == true ? 1 : 0) }
    public var calendarPeriod: String {
        guard let phase = market?.phase, phase != .season else { return weekName }
        return phase.rawValue
    }
    public func weekName(for week: Int) -> String {
        Self.weekName(week, regularSeasonWeeks: regularSeasonWeeks)
    }

    public static func weekName(_ week: Int, regularSeasonWeeks: Int = LeagueRules.standardSeasonWeeks) -> String {
        if (1...regularSeasonWeeks).contains(week) { return "Week \(week)" }
        switch week - regularSeasonWeeks {
        case 1: return "Wild card"
        case 2: return "Division playoffs"
        case 3: return "Conference finals"
        case 4: return "Championship"
        default: return "Season review"
        }
    }

    public mutating func advanceWeek() throws {
        guard userClub != nil, staffOffice?.retired != true else { throw CareerError.chooseJob }
        var next = self
        try next.playWeek()
        self = next
    }

    private mutating func playWeek() throws {
        guard !seasonEnded else { throw CareerError.seasonFinished }
        let finalRegularWeek = regularSeasonWeeks
        let isRegularSeason = week <= finalRegularWeek
        calendarNotice = nil
        calendarEvents = nil
        settleWaivers()
        let practice = openingPracticeRecruitment ? try fillRivalPracticeSquads() : []
        let rivalVacancy = try prepareRivalRosters()
        if week == 1 { reviewRivalVeteranExtensions() }
        if week.isMultiple(of: 2) && week <= lastTradeWeek { runTradeDesk() }
        // Selling clubs shop veterans in the two weeks before the deadline, when NFL deadline deals bunch up
        // (2021-25: 10 of 17 in-season player trades came after Week 8's games began).
        if ((lastTradeWeek - 1)...lastTradeWeek).contains(week) { runSellerDesk() }
        if rivalVacancy || dueForUpgradeReview || market?.offers.isEmpty == false { try resolveMarketRound(settlingWaivers: false) }
        try finishPracticeInvitations(practice)
        reviewRivalQuarterbackRooms()
        var changedTeachers: [Int: Int] = [:]
        if isRegularSeason {
            market?.recordTrainingWeek(year: year, clubs: clubs)
            changedTeachers = recordInstructionWeek()
        }
        let indices = schedule.indices.filter { schedule[$0].week == week && !schedule[$0].played }
        if week == 1 && rookieOptionTrackingYear == nil { rookieOptionTrackingYear = year }
        let optionTracking: Set<Int> = isRegularSeason && rookieOptionTrackingYear != nil ? rookieOptionPlayersToTrack() : []
        var injuries: [Int: Int] = [:]
        for index in indices {
            let fixture = schedule[index]
            let home = weeklyPlan(for: fixture.home, against: fixture.away)
            let away = weeklyPlan(for: fixture.away, against: fixture.home)
            var match = try FootballGame(home: home.team, away: away.team, seed: random.next(),
                                         playoff: !isRegularSeason, roof: StadiumRoof.of(club: fixture.home))
            var game = match.finish()
            if isRegularSeason { game.fileSchemeFilm(home: home.team.plan, away: away.team.plan) }
            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)
            observeMedicalAbsences(in: game)
            for play in game.events {
                if let id = play.injuredID {
                    injuries[id] = play.recoveryWeeks ?? 0
                    recordInjury(play, home: fixture.home, away: fixture.away, preseason: false, game: game)
                }
            }
            schedule[index].homeScore = game.homePoints
            schedule[index].awayScore = game.awayPoints
            if let userClub, fixture.includes(userClub) { latestGame = game }
            fileGame(game, fixture: fixture)
            if isRegularSeason {
                for club in [fixture.home, fixture.away] {
                    if let profile = changedTeachers[club] {
                        seasonInstruction?.fileRoleWork(clubs[club].players, game: game.players, profile: profile)
                    }
                }
                staffOffice?.creditRegularSeasonGame(schedule[index], year: year, game: game, regularSeasonWeeks: finalRegularWeek)
                fileCallFilm(game, year: year)
                recordRookieOptionSnaps(game, tracking: optionTracking)
                let home = Set(clubs[fixture.home].players.map(\.id))
                if let record = LeagueGameStats(game, year: year, fixture: fixture, homeRoster: home) {
                    if leagueGameStats == nil { leagueGameStats = [] }
                    leagueGameStats?.append(record)
                }
                if teamStatistics == nil { teamStatistics = [:] }
                for (id, line) in game.players {
                    statistics[id, default: PlayerLine()].add(line)
                    let team = home.contains(id) ? fixture.home : fixture.away
                    teamStatistics?[team, default: [:]][id, default: PlayerLine()].add(line)
                }
            } else {
                staffOffice?.creditPlayoffGame(schedule[index], regularSeasonWeeks: finalRegularWeek)
            }
        }
        refreshFilmBaselines()
        if isRegularSeason {
            market?.payDevelopmentalWeek(week, clubs: clubs, regularSeasonWeeks: finalRegularWeek)
            market?.recordActiveWeek(week, clubs: clubs, regularSeasonWeeks: finalRegularWeek)
        }
        practiceInstalledSchemes(for: clubsPreparingThisWeek)
        updateAvailability(injuries)
        if isRegularSeason { runDevelopmentCheckpoint(after: week) }
        draft?.remainingVisits = 3
        if (regularSeasonWeeks..<championshipWeek).contains(week) { try addNextRound() }
        // Practice toward the next game can hurt players too (#332). Clubs whose season is over don't practice.
        if week < championshipWeek {
            let practicing = week < regularSeasonWeeks ? Array(clubs.indices)
                : Array(Set(schedule.filter { $0.week == week + 1 }.flatMap { [$0.home, $0.away] })).sorted()
            for club in practicing { _ = practiceWeek(for: club, intensity: 1, camp: false) }
        }
        if week == championshipWeek {
            guard let title = schedule.first(where: { $0.week == championshipWeek }), let winner = title.winner else {
                throw CareerError.incompletePlayoffs
            }
            history.append(SeasonFinish(year: year, champion: winner,
                                        runnerUp: title.home == winner ? title.away : title.home,
                                        standings: standings))
            if let staffs = staffOffice?.staffs {
                var coaches: [Int: CoachOfRecord] = [:]
                for (club, staff) in staffs.enumerated() {
                    if let head = staff.first(where: { $0.role == .head }) { coaches[club] = CoachOfRecord(id: head.id, name: head.name) }
                }
                history[history.count - 1].headCoaches = coaches
            }
            fileCompetitiveRosters()
            market?.phase = .review
            recordFinalDraftSlots()
            archiveStatistics()
            awardCompensatoryPicks()
            fileHonorRolls()
            voteHallOfFame()
            archiveLeagueGames()
        }
        week += 1
        refreshTradeCalls()
        market?.newsWeek = week
    }

    mutating func recoverMedicalTime(weeks: Int = 1, ending date: String) {
        var reports = medicalArchive.live
        market?.recoverOffRosterPlayers { InjuryRecord.recover(&$0, weeks: weeks, date: date, reports: &reports) }
        for club in clubs.indices {
            for index in clubs[club].players.indices where clubs[club].players[index].weeksOut > 0 {
                InjuryRecord.recover(&clubs[club].players[index], weeks: weeks, date: date, reports: &reports)
            }
        }
        medicalArchive.live = reports
    }

    private var clubsPreparingThisWeek: [Int] {
        if week <= regularSeasonWeeks { return Array(clubs.indices) }
        if week == regularSeasonWeeks + 1 {
            // Both conference top seeds are preparing on their wild-card bye.
            let table = standings
            return (0..<2).flatMap { Standings.seeds(table, conference: $0) }
        }
        return schedule.filter { $0.week == week }.flatMap { [$0.home, $0.away] }
    }

    mutating func practiceInstalledSchemes(for participants: [Int]) {
        for club in participants {
            clubs[club].plan.offensiveFamiliarity = min(1, (clubs[club].plan.offensiveFamiliarity ?? 1) + 0.07)
            let defensiveStep = staffOffice?.activeMember(.defense, at: club)?.defensiveInstallStep ?? 0.07
            clubs[club].plan.defensiveFamiliarity = min(1, (clubs[club].plan.defensiveFamiliarity ?? 1) + defensiveStep)
            staffOffice?.lastPracticeBeforeInstall?.removeValue(forKey: club)
        }
        if staffOffice?.lastPracticeBeforeInstall?.isEmpty == true { staffOffice?.lastPracticeBeforeInstall = nil }
    }

    mutating func updateAvailability(_ injuries: [Int: Int]) {
        let date = market?.phase == .camp ? "After \(year + 1) Preseason \(campGamesPlayed ?? 1)" : "After \(year) \(weekName)"
        recoverMedicalTime(ending: date)
        for club in clubs.indices {
            for index in clubs[club].players.indices {
                if let weeks = injuries[clubs[club].players[index].id] { clubs[club].players[index].weeksOut = weeks }
            }
        }
    }

    private mutating func addNextRound() throws {
        let nextWeek = week + 1
        let table = standings
        let current = schedule.filter { $0.week == week }
        let winners = Set(current.compactMap(\.winner))
        if week > regularSeasonWeeks && winners.count != current.count { throw CareerError.incompletePlayoffs }
        if week == championshipWeek - 1 {
            let pair = winners.sorted()
            guard pair.count == 2 else { throw CareerError.incompletePlayoffs }
            schedule.append(Fixture(id: schedule.count, week: nextWeek, home: pair[year % 2], away: pair[1 - year % 2]))
            return
        }
        for conference in 0..<2 {
            let seeds = Standings.seeds(table, conference: conference)
            let playing: [Int]
            if week == regularSeasonWeeks { playing = Array(seeds.dropFirst()) }
            else { playing = seeds.filter { winners.contains($0) || (week == regularSeasonWeeks + 1 && $0 == seeds[0]) } }
            for n in 0..<(playing.count / 2) {
                schedule.append(Fixture(id: schedule.count, week: nextWeek, home: playing[n], away: playing[playing.count - n - 1]))
            }
        }
    }
}

extension PlayerLine {
    mutating func add(_ game: Self) {
        addDefensiveSpecialTeamsStats(game)
        if let filed = game.schemeSnaps {
            if schemeSnaps == nil { schemeSnaps = filed }
            else { schemeSnaps?.merge(filed, uniquingKeysWith: +) }
        }
        snaps += game.snaps
        attempts += game.attempts
        if let count = game.spikes { spikes = (spikes ?? 0) + count }
        completions += game.completions
        passYards += game.passYards
        interceptions += game.interceptions
        sacksTaken += game.sacksTaken
        if let measured = game.sackLoss {
            if sackLoss == nil { sackLoss = measured } else { sackLoss?.add(measured) }
        }
        passTD += game.passTD
        rushes += game.rushes
        rushYards += game.rushYards
        rushTD += game.rushTD
        if let sample = game.rushUsage {
            if rushUsage == nil { rushUsage = sample } else { rushUsage?.add(sample) }
        }
        preserveReceivingCoverage(adding: game)
        targets += game.targets
        catches += game.catches
        receivingYards += game.receivingYards
        receivingTD += game.receivingTD
        defensiveSacks += game.defensiveSacks
        takeaways += game.takeaways
        pressures += game.pressures
        if let breakups = game.passBreakups { passBreakups = (passBreakups ?? 0) + breakups }
        if let picks = game.interceptionsMade { interceptionsMade = (interceptionsMade ?? 0) + picks }
        fieldGoals += game.fieldGoals
        fieldGoalAttempts += game.fieldGoalAttempts
        if let punts = game.punting {
            var combined = punting ?? PuntingLine()
            combined.add(punts)
            punting = combined
        }
        if let special = game.specialSnaps { specialSnaps = (specialSnaps ?? 0) + special }
        if let passSnaps = game.linePassSnaps { linePassSnaps = (linePassSnaps ?? 0) + passSnaps }
        if let downed = game.puntsDowned { puntsDowned = (puntsDowned ?? 0) + downed }
        if let stops = game.puntStops { puntStops = (puntStops ?? 0) + stops }
        if let fumbles = game.contactFumbles {
            var total = contactFumbles ?? ContactFumbleLine()
            total.add(fumbles)
            contactFumbles = total
        }
        if let handling = game.puntMuffs {
            var total = puntMuffs ?? PuntMuffLine()
            total.add(handling)
            puntMuffs = total
        }
        if let recoveries = game.onsideRecoveries { onsideRecoveries = (onsideRecoveries ?? 0) + recoveries }
        if let count = game.returns {
            returns = (returns ?? 0) + count
            returnYards = (returnYards ?? 0) + (game.returnYards ?? 0)
            returnTD = (returnTD ?? 0) + (game.returnTD ?? 0)
        }
        if let observed = game.film {
            var total = film ?? FilmCounts()
            total.merge(observed)
            film = total
        }
    }
}
