import Foundation
@testable import PersonnelCore

enum TimeoutRateAudit {
    struct Club: Codable {
        let id: Int
        let management: Double
        var playClock = 0, other = 0, otherLate = 0

        init(_ club: GameClub) {
            id = club.id
            management = club.plan.gameManagement ?? StaffPlan.ordinaryGameManagement
        }

        mutating func record(_ event: PlayEvent) {
            if event.isPlayClockTimeout {
                playClock += 1
            } else {
                other += 1
                if (event.quarter == 2 || event.quarter == 4) && event.seconds <= 120 {
                    otherLate += 1
                }
            }
        }
    }

    struct Row: Codable {
        let fixture: Int
        let home, away: Club
    }

    static let multiplier: Double = {
        let setting = ProcessInfo.processInfo.environment["SUNDAY_TIMEOUT_RATE"]
        switch setting {
        case "released": return 1
        case "half": return 0.5
        default: fatalError("Expected SUNDAY_TIMEOUT_RATE to be released or half")
        }
    }()
    static var fixtures: [Row] = []

    static func record(_ game: GameRecord, fixture: Fixture, home: GameClub, away: GameClub) {
        precondition(fixture.home == home.id && fixture.away == away.id)
        var homeRow = Club(home), awayRow = Club(away)
        for event in game.events {
            guard let club = event.timeoutTeam else { continue }
            if club == homeRow.id {
                homeRow.record(event)
            } else {
                precondition(club == awayRow.id)
                awayRow.record(event)
            }
        }
        fixtures.append(Row(fixture: fixture.id, home: homeRow, away: awayRow))
    }
}
struct ClubScoring: Codable {
    let club: String
    let clubID: Int
    let openingOffenseGradeSum: Int
    var points = 0, passTD = 0, rushTD = 0, passYards = 0, rushYards = 0
    var attempts = 0, completions = 0, carries = 0, interceptions = 0, sacks = 0
    var fg = 0, fgAttempts = 0, pat = 0, patAttempts = 0, punts = 0
    mutating func record(_ p: PlayerLine) {
        passTD += p.passTD; rushTD += p.rushTD
        passYards += p.passYards; rushYards += p.rushYards
        attempts += p.attempts; completions += p.completions
        carries += p.rushes; interceptions += p.interceptions; sacks += p.sacksTaken
        fg += p.fieldGoals; fgAttempts += p.fieldGoalAttempts
        pat += p.kickScoring?.extraPoints ?? 0; patAttempts += p.kickScoring?.extraPointAttempts ?? 0
        punts += p.punting?.punts ?? 0
    }
}

struct Possession: Codable {
    var club: Int
    var firstSpot: Int
    var reachedTwenty = false
    var snappedInsideTwenty = false
    var outcome = "end of period or possession"
}

private extension PlayEvent {
    var isOffensiveSnap: Bool {
        switch kind {
        case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel:
            return true
        case .kickoff, .punt, .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty:
            return false
        }
    }

    var scoredOffensiveTouchdown: Bool { points >= 6 && scoringTeam == offenseID }
}

struct DownResult: Codable {
    var attempts = 0
    var converted = 0

    mutating func record(_ play: PlayEvent) {
        attempts += 1
        if play.firstDown || play.scoredOffensiveTouchdown { converted += 1 }
    }
}

struct FeaturedFlow: Codable {
    var games = 0
    var earlyDownSnaps = 0, earlyDownYards = 0, gainsOfTwenty = 0
    var possessions = 0, punts = 0, touchdowns = 0
    var redZonePossessions = 0, redZoneTouchdowns = 0
    var startSpots = [String: Int]()
    var third = [String: DownResult](), fourth = [String: DownResult]()

    mutating func record(_ play: PlayEvent) {
        guard play.isOffensiveSnap else { return }
        if play.yards >= 20 { gainsOfTwenty += 1 }
        switch play.down {
        case 1, 2:
            earlyDownSnaps += 1
            earlyDownYards += play.yards
        case 3: third[distanceBand(play.toGo), default: DownResult()].record(play)
        case 4: fourth[distanceBand(play.toGo), default: DownResult()].record(play)
        default: break
        }
    }

    mutating func record(_ drive: Possession) {
        possessions += 1
        if drive.outcome == "punt" { punts += 1 }
        let touchdown = drive.outcome == "offensive touchdown"
        if touchdown { touchdowns += 1 }
        if drive.snappedInsideTwenty {
            redZonePossessions += 1
            if touchdown { redZoneTouchdowns += 1 }
        }
        let band: String
        switch drive.firstSpot {
        case ...20: band = "own 20 or deeper"
        case 21...40: band = "own 21-40"
        case 41...59: band = "midfield"
        case 60...79: band = "opponent 21-40"
        default: band = "opponent 20 or closer"
        }
        startSpots[band, default: 0] += 1
    }

    private func distanceBand(_ yards: Int) -> String {
        switch yards {
        case ...1: return "1 or less"
        case 2...3: return "2-3"
        case 4...6: return "4-6"
        case 7...10: return "7-10"
        default: return "11+"
        }
    }
}

func possessions(_ game: GameRecord) -> [Possession] {
    var result = [Possession]()
    var drive: Possession?
    var previousQuarter = 1
    func end(_ outcome: String? = nil) {
        guard var finished = drive else { return }
        if let outcome { finished.outcome = outcome }
        result.append(finished)
        drive = nil
    }
    for play in game.events {
        if (previousQuarter == 2 && play.quarter >= 3) || (previousQuarter <= 4 && play.quarter > 4) { end() }
        previousQuarter = play.quarter
        if play.kind == .kickoff { end(); continue }
        if let d = drive, d.club != play.offenseID { end() }
        if drive == nil { drive = Possession(club: play.offenseID, firstSpot: play.spot) }
        if play.spot >= 80 {
            drive?.reachedTwenty = true
            if play.isOffensiveSnap { drive?.snappedInsideTwenty = true }
        }
        if play.kind == .fieldGoal { end("field goal") }
        else if play.kind == .missedKick { end("missed field goal") }
        else if play.kind == .punt { end("punt") }
        else if play.scoredOffensiveTouchdown { end("offensive touchdown") }
        else if play.turnoverLostBy == play.offenseID { end("turnover") }
        else if play.points > 0 { end("opponent score") }
        else if play.down == 4 && !play.firstDown && ![.offensivePenalty,.defensivePenalty].contains(play.kind) {
            end("fourth down stopped")
        }
    }
    end()
    return result
}


struct ScheduledScore: Codable {
    let fixture, week, home, away, homePoints, awayPoints: Int

    init(_ game: Fixture) {
        precondition(game.played)
        fixture = game.id
        week = game.week
        home = game.home
        away = game.away
        homePoints = game.homeScore!
        awayPoints = game.awayScore!
    }
}

struct ScoringTrade: Codable {
    struct Player: Codable {
        let id: Int
        let position: Position
        let grade: Int

        init(_ athlete: Athlete) {
            id = athlete.id
            position = athlete.position
            grade = athlete.grade
        }
    }

    let year, week, buyer, seller: Int
    let sent, acquired: [Player]
}

enum ScoringTradeAudit {
    static var current: [ScoringTrade] = []

    static func record(_ trade: TradeProposal, year: Int, week: Int, sent: [Athlete], acquired: [Athlete]) {
        current.append(ScoringTrade(year: year, week: week, buyer: trade.buyer, seller: trade.seller,
                                    sent: sent.map(ScoringTrade.Player.init), acquired: acquired.map(ScoringTrade.Player.init)))
    }

    static func journal(in career: Career) -> [LeagueTransaction] {
        (career.market?.transactionSeasons?[career.year] ?? []).filter {
            $0.phase == .season && $0.summary.contains(" traded ")
        }
    }

    static func verify(in career: Career, user: Int, seed: UInt64, opening: [LeagueTransaction]) -> [ScoringTrade] {
        let journal = journal(in: career)
        guard journal.starts(with: opening) else { fatalError("Seed \(seed): the opening trade journal changed.") }
        let reports = journal.dropFirst(opening.count)
        guard reports.count == current.count else {
            fatalError("Seed \(seed): tracked \(current.count) trades, but there are \(reports.count) new journal entries after \(opening.count) opening trades.")
        }
        for (report, trade) in zip(reports, current) {
            guard trade.year == career.year, trade.week == report.week, (1...18).contains(trade.week),
                  trade.buyer != user, trade.seller != user, report.clubIDs == [trade.buyer, trade.seller],
                  report.playerIDs == (trade.sent + trade.acquired).map(\.id) else {
                fatalError("Seed \(seed), Week \(trade.week): recorded trade does not match the journal entry \(report.summary)")
            }
        }
        return current
    }
}

struct Season: Codable {
    let seed: UInt64
    let user: Int
    let clubs: [ClubScoring]
    let featuredDrives: [String:Int]
    let featuredDrivesStartingInsideTwenty: [String:Int]
    let featuredDrivesSnappingInRedZone: [String:Int]
    let featuredGames: Int
    let featuredFlowByClub: [Int: FeaturedFlow]
    let schedule: [ScheduledScore]
    let trades: [ScoringTrade]
    let timeouts: [TimeoutRateAudit.Row]
}

func openingOffenseGradeSum(_ team: GameClub, in career: Career) -> Int {
    let positions: [Position] = [.qb, .rb, .wr, .te, .ot, .og, .c]
    let starters = positions.flatMap { position in
        team.depth(at: position).prefix(position.startingJobs(in: team.plan))
    }
    precondition(starters.count == 11, "\(team.name) began without eleven offensive starters")
    return starters.reduce(0) { $0 + career.staffGrade(of: $1, for: team.id) }
}

struct UnitArm: Encodable {
    var points = 0
    var flow = FeaturedFlow()

    mutating func record(_ book: GameRecord, club: Int) {
        points += book.homeID == club ? book.homePoints : book.awayPoints
        flow.games += 1
        for play in book.events where play.offenseID == club { flow.record(play) }
        for drive in possessions(book) where drive.club == club { flow.record(drive) }
    }
}

struct UnitControl: Encodable {
    let seed: UInt64
    let club, donor: Int
    let clubName, donorName: String
    let clubGrade, donorGrade: Int
    let sameOffense: Bool
    let arms: [String: UnitArm]
}

func compareUnits(seed: UInt64, jobIndex: Int, club: Int) throws -> UnitControl {
    var career = Career(seed: seed)
    try career.acceptJob(career.openings[jobIndex])
    let team = career.clubs[club]
    let fixtures = career.schedule.filter { $0.week <= 18 && $0.includes(club) }
    precondition(fixtures.count == 17)
    let opponents = Set(fixtures.map { $0.home == club ? $0.away : $0.home })
    let grade = career.clubs.map { openingOffenseGradeSum($0, in: career) }
    let orderedGrades = grade.sorted()
    let median = (orderedGrades[15] + orderedGrades[16]) / 2
    let donors = career.clubs.filter { $0.id != club && !opponents.contains($0.id) && grade[$0.id] > grade[club] }
    let similarOffense = donors.filter { $0.plan.offense == team.plan.offense }
    let candidates = similarOffense.isEmpty ? donors : similarOffense
    guard let donor = candidates.min(by: {
        (abs(grade[$0.id] - median), $0.id) < (abs(grade[$1.id] - median), $1.id)
    }) else {
        preconditionFailure("\(team.name) has no stronger unscheduled donor")
    }
    let line: Set<Position> = [.ot, .og, .c]
    let receivers: Set<Position> = [.wr, .te]
    let groups: [(String, Set<Position>)] = [
        ("original", []), ("line", line), ("receivers", receivers), ("quarterbacks", [.qb]), ("backs", [.rb]),
        ("wholeOffense", line.union(receivers).union([.qb, .rb])), ("staff", []),
    ]
    var arms = [String: UnitArm]()
    for (key, group) in groups {
        var offense = team
        offense.players.removeAll { group.contains($0.position) }
        offense.players += donor.players.filter { group.contains($0.position) }
        if key == "staff" { offense.plan = donor.plan }

        var sample = UnitArm()
        for fixture in fixtures {
            let home = fixture.home == club ? offense : career.clubs[fixture.home]
            let away = fixture.away == club ? offense : career.clubs[fixture.away]
            precondition(Set(home.players.map(\.id)).isDisjoint(with: away.players.map(\.id)))
            for repeatIndex in 0..<8 {
                let gameSeed = seed &* 65_537 &+ UInt64(fixture.id) &* 1_009 &+ UInt64(repeatIndex)
                var game = try FootballGame(home: home, away: away, seed: gameSeed)
                sample.record(game.finish(), club: club)
            }
        }
        precondition(sample.flow.games == 136)
        arms[key] = sample
    }
    return UnitControl(seed: seed, club: club, donor: donor.id, clubName: team.name, donorName: donor.name,
                       clubGrade: grade[club], donorGrade: grade[donor.id], sameOffense: team.plan.offense == donor.plan.offense,
                       arms: arms)
}

if CommandLine.arguments.dropFirst().first == "--unit-control" {
    let arguments = CommandLine.arguments
    guard arguments.count == 6, let seed = UInt64(arguments[2]), let job = Int(arguments[3]),
          (0..<3).contains(job), let club = Int(arguments[4]), (0..<32).contains(club) else {
        fputs("Usage: scoring-across-the-league --unit-control SEED JOB_INDEX CLUB_ID OUTPUT.json\n", stderr)
        exit(2)
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(compareUnits(seed: seed, jobIndex: job, club: club))
        .write(to: URL(fileURLWithPath: arguments[5]))
    exit(0)
}

if CommandLine.arguments.dropFirst().first == "--check-repeat" {
    let decoder = JSONDecoder()
    let cohort = try decoder.decode([Season].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
    let repeatRun = try decoder.decode([Season].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3])))
    precondition(!cohort.isEmpty && repeatRun.count == 1)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let first = try encoder.encode([cohort[0]])
    let repeated = try encoder.encode(repeatRun)
    precondition(first == repeated, "First calendar changed on repeat")
    exit(0)
}

guard CommandLine.arguments.count == 4, let count = Int(CommandLine.arguments[1]), count > 0,
      let firstSeed = UInt64(CommandLine.arguments[2]) else {
    fputs("Usage: scoring-across-the-league COUNT FIRST_SEED OUTPUT.json\n", stderr)
    exit(2)
}
let file = URL(fileURLWithPath: CommandLine.arguments[3])
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
var seasons = [Season]()
for index in 0..<count {
    let seed = firstSeed + UInt64(index) * 157
    var career = Career(seed: seed)
    let club = career.openings[index % 3]
    try career.acceptJob(club)
    let openingOffense = career.clubs.map { openingOffenseGradeSum($0, in: career) }
    let openingTrades = ScoringTradeAudit.journal(in: career)
    ScoringTradeAudit.current = []
    TimeoutRateAudit.fixtures.removeAll(keepingCapacity: true)
    var flowByClub = [Int: FeaturedFlow]()
    var chart = [String:Int](), deep = [String:Int](), redZone = [String:Int](), featured = 0
    while career.week <= 18 {
        let played = career.schedule.contains { $0.week == career.week && $0.includes(club) }
        try career.advanceWeek()
        if played, let game = career.latestGame {
            featured += 1
            precondition(game.final && [game.homeID, game.awayID].contains(club))
            for team in [game.homeID, game.awayID] {
                flowByClub[team, default: FeaturedFlow()].games += 1
            }
            for play in game.events {
                flowByClub[play.offenseID, default: FeaturedFlow()].record(play)
            }
            for drive in possessions(game) {
                chart[drive.outcome,default:0] += 1
                if drive.firstSpot <= 20 { deep[drive.outcome,default:0] += 1 }
                if drive.reachedTwenty { redZone[drive.outcome,default:0] += 1 }
                flowByClub[drive.club, default: FeaturedFlow()].record(drive)
            }
        }
    }
    let games = career.schedule.filter { $0.week <= 18 }
    precondition(games.count == 272 && featured == 17)
    let timeouts = TimeoutRateAudit.fixtures.sorted { $0.fixture < $1.fixture }
    precondition(timeouts.count == 272 && Set(timeouts.map(\.fixture)) == Set(games.map(\.id)))
    let clubs = career.clubs.map { team in
        var totals = ClubScoring(club: team.name, clubID: team.id, openingOffenseGradeSum: openingOffense[team.id])
        let schedule = games.filter { $0.includes(team.id) }
        precondition(schedule.count == 17)
        totals.points = schedule.reduce(0) { $0 + ($1.home == team.id ? $1.homeScore! : $1.awayScore!) }
        for line in career.teamStatistics![team.id]!.values { totals.record(line) }
        return totals
    }
    seasons.append(Season(seed: seed, user: club, clubs: clubs, featuredDrives: chart,
                          featuredDrivesStartingInsideTwenty: deep,
                          featuredDrivesSnappingInRedZone: redZone, featuredGames: featured,
                          featuredFlowByClub: flowByClub, schedule: games.map(ScheduledScore.init),
                          trades: ScoringTradeAudit.verify(in: career, user: club, seed: seed, opening: openingTrades),
                          timeouts: timeouts))
}
try encoder.encode(seasons).write(to: file)
