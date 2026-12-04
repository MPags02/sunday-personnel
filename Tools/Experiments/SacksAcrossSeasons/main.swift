import Foundation
@testable import PersonnelCore

struct Talent: Encodable {
    var age = 0, power = 0.0, speed = 0.0, technique = 0.0, awareness = 0.0

    mutating func record(_ player: Athlete, times: Int) {
        let weight = Double(times)
        age += player.age * times
        power += player.skills.power * weight
        speed += player.skills.speed * weight
        technique += player.skills.technique * weight
        awareness += player.skills.awareness * weight
    }
}

enum Role: String, Hashable, Encodable, CaseIterable {
    case passers, blockers, rushers

    func snaps(in line: PlayerLine) -> Int {
        switch self {
        case .passers: return line.attempts + line.sacksTaken
        case .blockers: return line.linePassSnaps ?? 0
        case .rushers: return line.film?.rushOpportunities ?? 0
        }
    }

    func selects(_ position: Position) -> Bool {
        switch self {
        case .passers: return position == .qb
        case .blockers: return [.ot, .og, .c].contains(position)
        case .rushers: return [.edge, .dt, .lb].contains(position)
        }
    }
}

struct OpeningGroup: Encodable {
    var players = 0
    var talent = Talent()
}

struct Exposure: Encodable {
    var snaps = 0, starterSnaps = 0, unidentifiedSnaps = 0
    var talent = Talent()
    private var players: [Int: Int] = [:]

    mutating func record(_ id: Int, times: Int, starter: Bool, known: Athlete?) {
        snaps += times
        players[id, default: 0] += times
        if starter { starterSnaps += times }
        if let known { talent.record(known, times: times) }
        else { unidentifiedSnaps += times }
    }

    private enum CodingKeys: String, CodingKey {
        case snaps, starterSnaps, unidentifiedSnaps, talent, mostUsedSnaps, distinctPlayers
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(snaps, forKey: .snaps)
        try container.encode(starterSnaps, forKey: .starterSnaps)
        try container.encode(unidentifiedSnaps, forKey: .unidentifiedSnaps)
        try container.encode(talent, forKey: .talent)
        try container.encode(players.values.max() ?? 0, forKey: .mostUsedSnaps)
        try container.encode(players.count, forKey: .distinctPlayers)
    }
}

struct ClubSeason: Encodable {
    let club, attempts, sacksTaken: Int
    let attemptsFaced, sacksMade, points: Int
    let sacksCredited: Double
    let openingOffense, openingDefense: String
    let openingStarterIDs: [Int]
    let openingStarters: [String: OpeningGroup]
    let usage: [String: Exposure]
}

struct GameIdentity: Encodable {
    let fixture, week, home, away: Int
}

struct Season: Encodable {
    let seed: UInt64
    let index, year, games, gm: Int
    let schedule: [GameIdentity]
    let clubs: [ClubSeason]
}

struct ClubPassingArchive {
    var attempts = 0, sacksTaken = 0, attemptsFaced = 0, sacksMade = 0, points = 0
}

func clubPassingArchive(_ games: [LeagueGameStats], clubCount: Int) -> [ClubPassingArchive] {
    var result = Array(repeating: ClubPassingArchive(), count: clubCount)
    for game in games {
        guard let counts = game.readCounts() else { preconditionFailure("Game \(game.fixture) lacks archived counts.") }
        let homePlayers = Set(game.homePlayerIDs)
        func count(_ key: String) -> (home: Int, away: Int) {
            var home = 0, away = 0
            for (player, value) in counts[key, default: [:]] {
                if homePlayers.contains(player) { home += value }
                else { away += value }
            }
            return (home, away)
        }
        let attempts = count("passAttempts")
        let sacks = count("measuredSacksTaken")
        result[game.home].attempts += attempts.home
        result[game.away].attempts += attempts.away
        result[game.home].sacksTaken += sacks.home
        result[game.away].sacksTaken += sacks.away
        result[game.home].attemptsFaced += attempts.away
        result[game.away].attemptsFaced += attempts.home
        result[game.home].sacksMade += sacks.away
        result[game.away].sacksMade += sacks.home
        result[game.home].points += game.homePoints
        result[game.away].points += game.awayPoints
    }
    return result
}

func currentPlayers(in career: Career) -> [Int: Athlete] {
    let injured = career.market?.reserves?.injured.values.flatMap { $0 } ?? []
    return Dictionary((injured + career.clubs.flatMap(\.players)).map { ($0.id, $0) },
                      uniquingKeysWith: { _, active in active })
}

func measure(_ career: inout Career, seed: UInt64, index: Int, gm: Int) throws -> Season {
    let opening = career.clubs
    let starterIDs = opening.map { club in
        Set(Position.allCases.flatMap { club.depth(at: $0).prefix($0.startingJobs(in: club.plan)).map(\.id) })
    }
    var usage = Array(repeating: [Role: Exposure](), count: opening.count)
    var before = career.teamStatistics ?? [:]
    for week in 1...18 {
        precondition(career.week == week)
        let atKickoff = currentPlayers(in: career)
        try career.advanceWeek()
        let after = career.teamStatistics ?? [:]
        let afterPlay = currentPlayers(in: career)
        for (club, lines) in after {
            for (id, line) in lines {
                let prior = before[club]?[id] ?? PlayerLine()
                for role in Role.allCases {
                    let played = role.snaps(in: line) - role.snaps(in: prior)
                    precondition(played >= 0)
                    if played > 0 {
                        usage[club][role, default: Exposure()].record(id, times: played,
                            starter: starterIDs[club].contains(id), known: atKickoff[id] ?? afterPlay[id])
                    }
                }
            }
        }
        before = after
    }

    let games = (career.leagueGameStats ?? []).filter { $0.year == career.year }
    precondition(games.count == 272 && Set(games.map(\.fixture)).count == games.count)
    let archive = clubPassingArchive(games, clubCount: opening.count)
    let schedule = games.sorted { $0.fixture < $1.fixture }.map {
        GameIdentity(fixture: $0.fixture, week: $0.week, home: $0.home, away: $0.away)
    }
    let clubs = opening.map { club in
        let lines = before[club.id] ?? [:]
        let observed = archive[club.id]
        let attempts = lines.values.reduce(0) { $0 + $1.attempts }
        let sacksTaken = lines.values.reduce(0) { $0 + $1.sacksTaken }
        let sacksCredited = lines.values.reduce(0) { $0 + $1.defensiveSacks }
        precondition(attempts == observed.attempts && sacksTaken == observed.sacksTaken,
                     "Club \(club.id) passing totals must match the archive.")
        precondition(sacksCredited == Double(observed.sacksMade), "Club \(club.id) sack credits must match the archive.")
        let starters = Dictionary(uniqueKeysWithValues: Role.allCases.map { role in
            let players = club.players.filter { starterIDs[club.id].contains($0.id) && role.selects($0.position) }
            var group = OpeningGroup()
            group.players = players.count
            for player in players { group.talent.record(player, times: 1) }
            return (role.rawValue, group)
        })
        return ClubSeason(club: club.id, attempts: attempts, sacksTaken: sacksTaken,
                          attemptsFaced: observed.attemptsFaced, sacksMade: observed.sacksMade, points: observed.points,
                          sacksCredited: sacksCredited,
                          openingOffense: club.plan.offense.rawValue, openingDefense: club.plan.defense.rawValue,
                          openingStarterIDs: starterIDs[club.id].sorted(),
                          openingStarters: starters,
                          usage: Dictionary(uniqueKeysWithValues: usage[club.id].map { ($0.key.rawValue, $0.value) }))
    }
    return Season(seed: seed, index: index, year: career.year, games: games.count, gm: gm, schedule: schedule, clubs: clubs)
}

let args = CommandLine.arguments
guard args.count >= 3, let seasons = Int(args[1]), (1...12).contains(seasons),
      args.dropFirst(2).allSatisfy({ UInt64($0) != nil }) else {
    fputs("Usage: sacks-across-seasons SEASONS SEED [SEED ...] > seasons.jsonl\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let output = FileHandle.standardOutput
for seed in args.dropFirst(2).compactMap(UInt64.init) {
    var career = Career(seed: seed)
    guard let gm = career.openings.first else { throw CareerError.noVacancy }
    try career.acceptJob(gm)
    for index in 1...seasons {
        let result = try measure(&career, seed: seed, index: index, gm: gm)
        output.write(try encoder.encode(result))
        output.write(Data([10]))
        if index == seasons { break }
        while !career.seasonEnded { try career.advanceWeek() }
        career.userClub = nil
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try career.resolveMarketRound(settlingWaivers: true) }
        try career.beginDraft()
        try career.rollCalendar()
        career.userClub = gm
    }
}
