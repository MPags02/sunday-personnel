import Foundation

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

func openingOffenseGradeSum(_ team: GameClub, in career: Career) -> Int {
    let positions: [Position] = [.qb, .rb, .wr, .te, .ot, .og, .c]
    let starters = positions.flatMap { position in
        team.depth(at: position).prefix(position.startingJobs(in: team.plan))
    }
    precondition(starters.count == 11, "\(team.name) began without eleven offensive starters")
    return starters.reduce(0) { $0 + career.staffGrade(of: $1, for: team.id) }
}

struct OpeningClub: Codable {
    let clubID: Int
    let openingOffenseGradeSum: Int
}

struct OpeningWeek: Codable {
    let seed: UInt64
    let user: Int
    let clubs: [OpeningClub]
    let schedule: [ScheduledScore]
}

let roots: [UInt64] = [812471, 814355, 912471, 914355]
var openings: [OpeningWeek] = []
for firstSeed in roots {
    for index in 0..<12 {
        let seed = firstSeed + UInt64(index) * 157
        var career = Career(seed: seed)
        let club = career.openings[index % 3]
        try career.acceptJob(club)
        precondition(career.week == 1)
        let clubs = career.clubs.map {
            OpeningClub(clubID: $0.id, openingOffenseGradeSum: openingOffenseGradeSum($0, in: career))
        }
        try career.advanceWeek()
        let games = career.schedule.filter { $0.week == 1 }
        precondition(games.count == 16 && games.allSatisfy(\.played))
        openings.append(OpeningWeek(seed: seed, user: club, clubs: clubs, schedule: games.map(ScheduledScore.init)))
    }
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(openings).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
