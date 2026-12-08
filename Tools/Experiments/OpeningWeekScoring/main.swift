import Foundation

struct ScheduledScore: Codable, Equatable {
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

func openingOffenseGradeSum(_ team: GameClub, in career: Career) -> Int {
    let positions: [Position] = [.qb, .rb, .wr, .te, .ot, .og, .c]
    let starters = positions.flatMap { position in
        team.depth(at: position).prefix(position.startingJobs(in: team.plan))
    }
    precondition(starters.count == 11, "\(team.name) began without eleven offensive starters")
    return starters.reduce(0) { $0 + career.staffGrade(of: $1, for: team.id) }
}

struct OpeningClub: Codable, Equatable {
    let clubID: Int
    let openingOffenseGradeSum: Int
}

struct OpeningWeek: Codable, Equatable {
    let seed: UInt64
    let user: Int
    let clubs: [OpeningClub]
    let schedule: [ScheduledScore]
}

struct WeekOneTotals: Codable, Equatable {
    var fixtures = 0
    var playClockTimeouts = 0
    var fourthDownTries = 0
    var twoPointTries = 0
}

enum WeekOneRules {
    static var mask = 0
    static var totals = WeekOneTotals()
    static var clock: Bool { mask & 1 != 0 }
    static var judgment: Bool { mask & 2 != 0 }
    static var installation: Bool { mask & 4 != 0 }

    static func record(_ game: GameRecord) {
        totals.fixtures += 1
        for club in [game.homeID, game.awayID] {
            let decisions = game.coachDecisions(for: club)
            totals.playClockTimeouts += decisions.playClockTimeouts
            totals.fourthDownTries += decisions.wentForIt
            totals.twoPointTries += decisions.twoPointTries
        }
    }
}

struct WeekOneScenario: Codable, Equatable {
    let mask: Int
    let opening: OpeningWeek
    let totals: WeekOneTotals
}

func replay(_ original: Career, seed: UInt64, club: Int, clubs: [OpeningClub], mask: Int) throws -> WeekOneScenario {
    WeekOneRules.mask = mask
    WeekOneRules.totals = WeekOneTotals()
    var career = original
    precondition(career.week == 1)
    try career.advanceWeek()
    let games = career.schedule.filter { $0.week == 1 }
    precondition(games.count == 16 && games.allSatisfy(\.played) && WeekOneRules.totals.fixtures == games.count)
    let opening = OpeningWeek(seed: seed, user: club, clubs: clubs, schedule: games.map(ScheduledScore.init))
    return WeekOneScenario(mask: mask, opening: opening, totals: WeekOneRules.totals)
}

guard CommandLine.arguments.count == 3, let firstSeed = UInt64(CommandLine.arguments[1]) else {
    fatalError("Use the first seed and the output path")
}
var results: [WeekOneScenario] = []
for index in 0..<12 {
    WeekOneRules.mask = 7
    let seed = firstSeed + UInt64(index) * 157
    var opening = Career(seed: seed)
    let club = opening.openings[index % 3]
    try opening.acceptJob(club)
    let clubs = opening.clubs.map { OpeningClub(clubID: $0.id, openingOffenseGradeSum: openingOffenseGradeSum($0, in: opening)) }
    for mask in 0..<8 {
        let result = try replay(opening, seed: seed, club: club, clubs: clubs, mask: mask)
        if index == 0 && (mask == 0 || mask == 7) {
            let duplicate = try replay(opening, seed: seed, club: club, clubs: clubs, mask: mask)
            precondition(result == duplicate, "The repeated first calendar changed")
        }
        results.append(result)
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(results).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
