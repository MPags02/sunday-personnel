import Foundation

struct KickBand: Encodable {
    var opportunities = 0, attempts = 0, makes = 0
}

enum RecordVolumeAudit {
    static var games = 0
    static var byDistance: [String: KickBand] = [:]
    static var byKicker: [Int: [String: KickBand]] = [:]

    static func record(_ game: GameRecord) {
        games += 1
        for play in game.events where play.down == 4 || play.kind == .fieldGoal || play.kind == .missedKick {
            guard ![.offensivePenalty, .defensivePenalty, .kickoff].contains(play.kind) else { continue }
            let band: String
            switch 117 - play.spot {
            case ..<30: band = "under 30"
            case 30..<40: band = "30–39"
            case 40..<50: band = "40–49"
            case 50..<60: band = "50–59"
            case 60..<70: band = "60–69"
            default: band = "70+"
            }
            if play.down == 4 { byDistance[band, default: KickBand()].opportunities += 1 }
            guard play.kind == .fieldGoal || play.kind == .missedKick else { continue }
            let made = play.kind == .fieldGoal
            byDistance[band, default: KickBand()].attempts += 1
            if made { byDistance[band, default: KickBand()].makes += 1 }
            if let kicker = play.carrierID {
                byKicker[kicker, default: [:]][band, default: KickBand()].attempts += 1
                if made { byKicker[kicker, default: [:]][band, default: KickBand()].makes += 1 }
            }
        }
    }
}

struct SeasonTotals: Encodable {
    var attempts = 0, completions = 0, passingYards = 0, targets = 0, receptions = 0, receivingYards = 0
    var fieldGoalAttempts = 0, fieldGoals = 0

    init(_ line: PlayerLine) {
        attempts = line.attempts
        completions = line.completions
        passingYards = line.passYards
        targets = line.targets
        receptions = line.catches
        receivingYards = line.receivingYards
        fieldGoalAttempts = line.fieldGoalAttempts
        fieldGoals = line.fieldGoals
    }

    init(lines: some Sequence<PlayerLine>) {
        for line in lines {
            attempts += line.attempts
            completions += line.completions
            passingYards += line.passYards
            targets += line.targets
            receptions += line.catches
            receivingYards += line.receivingYards
            fieldGoalAttempts += line.fieldGoalAttempts
            fieldGoals += line.fieldGoals
        }
    }
}

struct Leader: Encodable {
    let produced: SeasonTotals
    let primaryClub: SeasonTotals?
    let kickDistances: [String: KickBand]?
}

struct Season: Encodable {
    let seed: UInt64
    let offset: Int
    let games: Int
    let league: SeasonTotals
    let leaders: [String: Leader]
    let kickDistances: [String: KickBand]
    let recordsExceeded: [String: Int]
}

func regularSeason(seed: UInt64, offset: Int, career: Career) -> Season {
    let lines = career.statistics
    let keys: [(String, KeyPath<PlayerLine, Int>, Int)] = [
        ("passingYards", \.passYards, 5477), ("receptions", \.catches, 149),
        ("receivingYards", \.receivingYards, 1964), ("fieldGoals", \.fieldGoals, 44)
    ]
    let split = career.teamStatistics ?? [:]
    var leaders: [String: Leader] = [:]
    var recordsExceeded: [String: Int] = [:]
    for (key, metric, record) in keys {
        guard let leader = lines.max(by: {
            ($0.value[keyPath: metric], -$0.key) < ($1.value[keyPath: metric], -$1.key)
        }) else { preconditionFailure("No season stats") }
        let club = split.filter { $0.value[leader.key] != nil }.max {
            ($0.value[leader.key]?.snaps ?? 0, -$0.key) < ($1.value[leader.key]?.snaps ?? 0, -$1.key)
        }
        leaders[key] = Leader(produced: SeasonTotals(leader.value),
                              primaryClub: club.map { SeasonTotals(lines: $0.value.values) },
                              kickDistances: key == "fieldGoals" ? RecordVolumeAudit.byKicker[leader.key] : nil)
        recordsExceeded[key] = lines.values.filter { $0[keyPath: metric] > record }.count
    }
    precondition(RecordVolumeAudit.games == 272, "A regular season must contain 272 games")
    return Season(seed: seed, offset: offset, games: RecordVolumeAudit.games,
                  league: SeasonTotals(lines: lines.values), leaders: leaders,
                  kickDistances: RecordVolumeAudit.byDistance, recordsExceeded: recordsExceeded)
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for argument in CommandLine.arguments.dropFirst() {
    guard let seed = UInt64(argument) else { fatalError("Invalid season seed") }
    var career = Career(seed: seed)
    let user = career.openings[0]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for offset in 0..<4 {
        RecordVolumeAudit.games = 0
        RecordVolumeAudit.byDistance = [:]
        RecordVolumeAudit.byKicker = [:]
        while career.week <= 18 { try career.advanceWeek() }
        print(String(decoding: try encoder.encode(regularSeason(seed: seed, offset: offset, career: career)), as: UTF8.self))
        guard offset < 3 else { continue }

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
}
