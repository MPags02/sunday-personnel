import Foundation

struct KickBand: Encodable {
    var opportunities = 0, attempts = 0, makes = 0
}

struct ReliableKickChoices: Encodable {
    var comparedKicks = 0, switchingToOffense = 0

    mutating func add(_ other: Self) {
        comparedKicks += other.comparedKicks
        switchingToOffense += other.switchingToOffense
    }
}

enum RecordVolumeAudit {
    static var collectChoices = false
    static var reliabilityChoicesByTeam: [Int: [String: ReliableKickChoices]] = [:]

    static func recordChoice(club: Int, kickDistance: Int, switchToOffense: Bool) {
        let key: String
        switch kickDistance {
        case ..<30: key = "under 30"
        case 30..<40: key = "30–39"
        case 40..<50: key = "40–49"
        case 50..<60: key = "50–59"
        case 60..<70: key = "60–69"
        default: key = "70+"
        }
        reliabilityChoicesByTeam[club, default: [:]][key, default: ReliableKickChoices()]
            .add(ReliableKickChoices(comparedKicks: 1, switchingToOffense: switchToOffense ? 1 : 0))
    }

    static var games = 0
    static var byDistance: [String: KickBand] = [:]
    static var byKicker: [Int: [String: KickBand]] = [:]

    static var byTeam: [Int: [String: KickBand]] = [:]

    static func recordSituations(_ game: GameRecord) {
        var score = [game.homeID: 0, game.awayID: 0]
        for play in game.events {
            defer { if let team = play.scoringTeam { score[team, default: 0] += play.points } }
            let kick = play.kind == .fieldGoal || play.kind == .missedKick
            if !kick {
                guard play.down == 4,
                      [.run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .punt].contains(play.kind) else { continue }
            }
            let club = play.offenseID
            let rival = club == game.homeID ? game.awayID : game.homeID
            let margin = score[club, default: 0] - score[rival, default: 0]
            let distance = 117 - play.spot
            let band: String
            switch distance {
            case ..<30: band = "under 30"
            case 30..<40: band = "30–39"
            case 40..<50: band = "40–49"
            case 50..<60: band = "50–59"
            case 60..<70: band = "60–69"
            default: band = "70+"
            }
            let clock: String
            if play.quarter == 2 && play.seconds <= 120 {
                clock = "end of first half"
            } else if (play.quarter == 4 && play.seconds <= 300) || play.quarter > 4 {
                if margin < -8 { clock = "late down by more than eight" }
                else if margin < 0 { clock = "late trailing" }
                else if margin == 0 { clock = "late tied" }
                else { clock = "late leading" }
            } else {
                clock = "ordinary"
            }
            let down: String
            if play.down != 4 { down = "early down" }
            else if play.toGo <= 2 { down = "1–2" }
            else if play.toGo <= 5 { down = "3–5" }
            else { down = "6+" }

            let key = "\(band) · \(down) · \(clock)"
            var line = byTeam[club, default: [:]][key, default: KickBand()]
            if play.down == 4 { line.opportunities += 1 }
            if kick { line.attempts += 1 }
            if play.kind == .fieldGoal { line.makes += 1 }
            byTeam[club, default: [:]][key] = line
        }
    }

    static func record(_ game: GameRecord) {
        games += 1
        recordSituations(game)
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
    let kickingSituations: [String: KickBand]
    let kickerLeaderSituations: [String: KickBand]
    let leaderClubAttempts: Int
    let attemptsByTeam: [Int]
    let reliableKickChoices: [String: ReliableKickChoices]
    let leaderReliableKickChoices: [String: ReliableKickChoices]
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

    let all = RecordVolumeAudit.byTeam
    let kicker = lines.max { ($0.value.fieldGoals, -$0.key) < ($1.value.fieldGoals, -$1.key) }?.key
    let kickerLeaderClub = split.max { first, second in
        let firstAttempts = kicker.flatMap { first.value[$0]?.fieldGoalAttempts } ?? 0
        let secondAttempts = kicker.flatMap { second.value[$0]?.fieldGoalAttempts } ?? 0
        return (firstAttempts, -first.key) < (secondAttempts, -second.key)
    }?.key
    var kickingSituations: [String: KickBand] = [:]
    for team in all.values {
        for (key, row) in team {
            kickingSituations[key, default: KickBand()].opportunities += row.opportunities
            kickingSituations[key, default: KickBand()].attempts += row.attempts
            kickingSituations[key, default: KickBand()].makes += row.makes
        }
    }
    let leaderSituations = kickerLeaderClub.flatMap { all[$0] } ?? [:]
    let attemptsByTeam = all.values.map { $0.values.reduce(0) { $0 + $1.attempts } }.sorted()
    var reliableKickChoices: [String: ReliableKickChoices] = [:]
    for club in RecordVolumeAudit.reliabilityChoicesByTeam.values {
        for (band, choices) in club {
            reliableKickChoices[band, default: ReliableKickChoices()].add(choices)
        }
    }
    let leaderReliableKickChoices = kickerLeaderClub.flatMap { RecordVolumeAudit.reliabilityChoicesByTeam[$0] } ?? [:]

    precondition(RecordVolumeAudit.games == 272, "A regular season must contain 272 games")
    let league = SeasonTotals(lines: lines.values)
    precondition(kickingSituations.values.reduce(0) { $0 + $1.attempts } == league.fieldGoalAttempts,
                 "Gamebook field-goal attempts match the season stats")
    precondition(kickingSituations.values.reduce(0) { $0 + $1.makes } == league.fieldGoals,
                 "Gamebook field goals made match the season stats")
    return Season(seed: seed, offset: offset, games: RecordVolumeAudit.games,
                  league: league, leaders: leaders,
                  kickDistances: RecordVolumeAudit.byDistance, recordsExceeded: recordsExceeded,
                  kickingSituations: kickingSituations, kickerLeaderSituations: leaderSituations,
                  leaderClubAttempts: kickerLeaderClub.flatMap { id in kicker.flatMap { split[id]?[$0]?.fieldGoalAttempts } } ?? 0,
                  attemptsByTeam: attemptsByTeam, reliableKickChoices: reliableKickChoices,
                  leaderReliableKickChoices: leaderReliableKickChoices)
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for argument in CommandLine.arguments.dropFirst() {
    guard let seed = UInt64(argument) else { fatalError("Invalid season seed") }
    var career = Career(seed: seed)
    let user = career.openings[0]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for offset in 0..<16 {
        RecordVolumeAudit.games = 0
        RecordVolumeAudit.byDistance = [:]
        RecordVolumeAudit.byKicker = [:]
        RecordVolumeAudit.byTeam = [:]
        RecordVolumeAudit.reliabilityChoicesByTeam = [:]
        while career.week <= 18 { try career.advanceWeek() }
        print(String(decoding: try encoder.encode(regularSeason(seed: seed, offset: offset, career: career)), as: UTF8.self))
        guard offset < 15 else { continue }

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
