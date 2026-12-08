import Foundation

struct RushLine: Encodable {
    var carries = 0, yards = 0, stuffed = 0, long = 0

    mutating func record(_ yards: Int) {
        carries += 1
        self.yards += yards
        if yards <= 0 { stuffed += 1 }
        if yards >= 20 { long += 1 }
    }
}

struct FiledRushGame: Encodable {
    let fixture, week, home, away, homePoints, awayPoints: Int
    var designed = RushLine()
    var homeBacks = RushLine()
    var awayBacks = RushLine()
}

enum AgeOnceAudit {
    static var games: [FiledRushGame] = []

    static func record(_ game: GameRecord, fixture: Fixture, home: GameClub, away: GameClub) {
        precondition(fixture.home == home.id && fixture.away == away.id)
        let backs = Set((home.players + away.players).filter { $0.position == .rb }.map(\.id))
        var row = FiledRushGame(fixture: fixture.id, week: fixture.week, home: home.id, away: away.id,
                               homePoints: game.homePoints, awayPoints: game.awayPoints)
        for play in game.events {
            guard let type = play.rushingType, type != .scramble, type != .kneel,
                  play.scrimmageTry == nil else { continue }
            row.designed.record(play.yards)
            guard play.handoffConcept != nil, let id = play.carrierID, backs.contains(id) else { continue }
            if play.offenseID == home.id {
                row.homeBacks.record(play.yards)
            } else {
                precondition(play.offenseID == away.id)
                row.awayBacks.record(play.yards)
            }
        }
        games.append(row)
    }
}

struct BackfieldRoster: Encodable {
    let backs, rated80, rated80Age30, ceilings: Int
    let averageSpeed: Double

    init(_ clubs: [GameClub]) {
        let runningBacks = clubs.flatMap(\.players).filter { $0.position == .rb }
        let rated = runningBacks.filter { $0.skills.grade(at: .rb) >= 80 }
        backs = runningBacks.count
        rated80 = rated.count
        rated80Age30 = rated.filter { $0.age >= 30 }.count
        ceilings = runningBacks.filter { $0.ceiling != nil }.count
        precondition(backs > 0)
        averageSpeed = runningBacks.reduce(0) { $0 + $1.skills.speed } / Double(backs)
    }
}

struct RecordedAgeOnceSeason: Encodable {
    let seed: UInt64
    let season: Int
    let opening, closing: BackfieldRoster
    let games: [FiledRushGame]
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for argument in CommandLine.arguments.dropFirst() {
    guard let seed = UInt64(argument) else { fatalError("Expected an integer calendar seed") }
    var career = Career(seed: seed)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for season in 1...16 {
        let opening = BackfieldRoster(career.clubs)
        let schedule = career.schedule.filter { $0.week <= 18 }
        precondition(schedule.count == 272)
        AgeOnceAudit.games.removeAll(keepingCapacity: true)
        for _ in 1...22 { try career.advanceWeek() }
        precondition(career.history.count == season)
        let played = career.schedule.filter { $0.week <= 18 }
        let expected = Dictionary(uniqueKeysWithValues: played.map { ($0.id, $0) })
        let games = AgeOnceAudit.games.sorted { $0.fixture < $1.fixture }
        precondition(Set(games.map(\.fixture)) == Set(schedule.map(\.id)) && games.count == 272)
        for game in games {
            guard let filed = expected[game.fixture] else { fatalError("The fixture is missing from the schedule") }
            precondition(game.week == filed.week && game.home == filed.home && game.away == filed.away)
            precondition(game.homePoints == filed.homeScore && game.awayPoints == filed.awayScore)
        }
        let record = RecordedAgeOnceSeason(seed: seed, season: season, opening: opening,
                                           closing: BackfieldRoster(career.clubs), games: games)
        print(String(decoding: try encoder.encode(record), as: UTF8.self))
        fputs("completed seed \(seed) season \(season)\n", stderr)
        guard season < 16 else { continue }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let board = career.draft, let prospect = board.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: club).high < $1.report(observer: club).high
            }) else { fatalError("A draft pick has no eligible player") }
            try career.chooseProspect(prospect.id)
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }
}
