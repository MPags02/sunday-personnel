import Foundation

struct DefenderCredit: Codable, Equatable {
    var breakups = 0
    var interceptions = 0

    init() {}

    init(_ line: PlayerLine) {
        breakups = line.passBreakups ?? 0
        interceptions = line.interceptionsMade ?? 0
    }

    var any: Bool { breakups > 0 || interceptions > 0 }

    mutating func add(_ other: Self) {
        breakups += other.breakups
        interceptions += other.interceptions
    }
}

struct Season: Encodable {
    let age: Int
    let calendar: BreakupCalendar
    let clubs: [Int: DefenderCredit]
}

enum SettledBreakupAudit {
    private static var calendar: BreakupCalendar?
    private static var played: Set<Int> = []
    private static var byClub: [Int: [Int: DefenderCredit]] = [:]
    private static var byPlayer: [Int: DefenderCredit] = [:]

    static func start(seed: UInt64, career: Career) {
        let fixtures = career.schedule.filter { $0.week <= 18 }.map { [$0.id, $0.week, $0.home, $0.away] }
        let rosters = career.clubs.map { [$0.id] + $0.players.map(\.id) }
        calendar = BreakupCalendar(seed: seed, fixtures: fixtures, rosters: rosters)
        played.removeAll(keepingCapacity: true)
        byClub.removeAll(keepingCapacity: true)
        byPlayer.removeAll(keepingCapacity: true)
    }

    static func record(_ game: GameRecord, fixture: Fixture, home: [Athlete], away: [Athlete]) {
        precondition(played.insert(fixture.id).inserted, "Duplicate regular-season fixture")
        let positions = Dictionary(uniqueKeysWithValues: (home + away).map { ($0.id, $0.position) })
        precondition(calendar != nil, "Season observer has not started")
        calendar?.record(game, fixtureID: fixture.id, positions: positions)
        let homePlayers = Set(home.map(\.id))
        for (player, line) in game.players {
            let credit = DefenderCredit(line)
            guard credit.any else { continue }
            let club = homePlayers.contains(player) ? fixture.home : fixture.away
            byClub[club, default: [:]][player, default: DefenderCredit()].add(credit)
            byPlayer[player, default: DefenderCredit()].add(credit)
        }
    }

    private static func credits(_ lines: [Int: PlayerLine]) -> [Int: DefenderCredit] {
        lines.mapValues(DefenderCredit.init).filter { $0.value.any }
    }

    static func finish(age: Int, career: Career) -> Season {
        guard let calendar, let officialClubs = career.teamStatistics else {
            preconditionFailure("Season credit is missing")
        }
        precondition(calendar.games == 272 && played == Set(calendar.fixtures.map { $0[0] }),
                     "The regular-season schedule is incomplete")
        precondition(byPlayer == credits(career.statistics), "Official player-season credit mismatch")
        let officialMisses = career.statistics.values.reduce(0) {
            $0 + $1.attempts - $1.completions - $1.interceptions
        }
        precondition(officialMisses == calendar.incompletions, "Official season incompletion mismatch")
        var clubs: [Int: DefenderCredit] = [:]
        for club in career.clubs {
            guard let lines = officialClubs[club.id] else { preconditionFailure("Missing club-season lines") }
            let official = credits(lines)
            precondition(byClub[club.id, default: [:]] == official, "Official club-season credit mismatch")
            clubs[club.id] = official.values.reduce(into: DefenderCredit()) { $0.add($1) }
        }
        return Season(age: age, calendar: calendar, clubs: clubs)
    }
}

guard CommandLine.arguments.count == 2, let seed = UInt64(CommandLine.arguments[1]) else {
    fputs("Usage: settled-pass-breakups SEED\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
var career = Career(seed: seed)
let user = career.openings[0]
try career.acceptJob(user)
career.staffOffice?.secureJob = true

for age in 1...4 {
    SettledBreakupAudit.start(seed: seed, career: career)
    while career.week <= 18 { try career.advanceWeek() }
    let season = SettledBreakupAudit.finish(age: age, career: career)
    FileHandle.standardOutput.write(try encoder.encode(season))
    FileHandle.standardOutput.write(Data([10]))
    guard age < 4 else { break }

    while !career.seasonEnded { try career.advanceWeek() }
    try career.openRetention()
    try career.openFreeAgency()
    try career.resolveMarketRound()
    try career.beginDraft()
    while career.market?.phase == .draft {
        guard let next = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
            ($0.publicRank ?? $0.id) < ($1.publicRank ?? $1.id)
        }) else { preconditionFailure("No prospect on the clock") }
        try career.chooseProspect(next.id)
    }
    try career.finishPreseason()
    try career.completeCampRoster(for: user)
    try career.startNextSeason()
}
