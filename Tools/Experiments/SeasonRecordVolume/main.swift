import Foundation

struct PassTotals: Encodable, Equatable {
    var opportunities = 0, catches = 0, yards = 0
    var chartedCatches = 0, chartedYards = 0, air = 0, afterCatch = 0

    mutating func record(_ play: PlayEvent) {
        opportunities += 1
        guard play.kind == .completion else { return }
        catches += 1
        yards += play.yards
        guard let targetDepth = play.pass?.targetAirYards else { return }
        // A catch in the end zone receives credit only to the goal line.
        let caughtDepth = min(targetDepth, 100 - play.spot)
        chartedCatches += 1
        chartedYards += play.yards
        air += caughtDepth
        afterCatch += play.yards - caughtDepth
    }
}

struct PassProfile: Encodable {
    var total = PassTotals()
    var byDepth: [String: PassTotals] = [:]
    var byScheme: [String: PassTotals] = [:]
    var byConcept: [String: PassTotals] = [:]

    mutating func record(_ play: PlayEvent) {
        let depth: String
        switch play.pass?.targetAirYards {
        case let value? where value < 0: depth = "behind line"
        case let value? where value < 10: depth = "0–9"
        case let value? where value < 20: depth = "10–19"
        case _?: depth = "20+"
        case nil: depth = "untraced"
        }

        let concept: String
        if play.spike == true { concept = "spike" }
        else if play.pass?.result == .thrownAway { concept = "throwaway" }
        else if play.pass?.screen != nil { concept = "screen" }
        else if play.pass?.hotAnswer == true { concept = "hot answer" }
        else if play.pass?.target == .outlet { concept = "outlet" }
        else if play.pass?.lookedDeep == true { concept = "downfield read" }
        else if play.pass != nil { concept = "short read" }
        else { concept = "untraced" }

        total.record(play)
        byDepth[depth, default: PassTotals()].record(play)
        byScheme[play.attack?.rawValue ?? "untraced", default: PassTotals()].record(play)
        byConcept[concept, default: PassTotals()].record(play)
    }

    func validate(_ opportunities: Int, _ catches: Int, _ yards: Int, _ description: String) {
        precondition(total.opportunities == opportunities && total.catches == catches && total.yards == yards,
                     "\(description): booked (\(opportunities), \(catches), \(yards)), film \(total)")
        for split in [byDepth, byScheme, byConcept] {
            precondition(split.values.map(\.opportunities).reduce(0, +) == opportunities)
            precondition(split.values.map(\.catches).reduce(0, +) == catches)
            precondition(split.values.map(\.yards).reduce(0, +) == yards)
            precondition(split.values.map(\.air).reduce(0, +) == total.air)
            precondition(split.values.map(\.afterCatch).reduce(0, +) == total.afterCatch)
        }
        precondition(total.air + total.afterCatch == total.chartedYards)
    }
}

struct KickingTotals: Encodable {
    struct Line: Encodable {
        var attempts = 0, makes = 0
    }

    var attempts = 0, makes = 0
    var fieldGoalFalseStarts = 0, fieldGoalNeutralZoneInfractions = 0, extraPointFlags = 0
    var immediateRekicks = 0, immediateMakeAfterFlag = 0
    var distances: [String: Line] = [:]

    mutating func record(_ plays: [PlayEvent], index: Int) {
        let play = plays[index]
        #if KICK_SNAP_FOULS
        if let flag = play.kickSnapFoul {
            if play.extraPointKickerID != nil {
                extraPointFlags += 1
            } else {
                switch flag.kind {
                case .falseStart: fieldGoalFalseStarts += 1
                case .neutralZoneInfraction: fieldGoalNeutralZoneInfractions += 1
                }
                let nextIndex = index + 1
                if nextIndex < plays.count {
                    let next = plays[nextIndex]
                    if next.offenseID == play.offenseID, next.kind == .fieldGoal || next.kind == .missedKick {
                        immediateRekicks += 1
                        if next.kind == .fieldGoal { immediateMakeAfterFlag += 1 }
                    }
                }
            }
        }
        #endif
        guard play.carrierID != nil, play.kind == .fieldGoal || play.kind == .missedKick else { return }
        let distance = 117 - play.spot
        let band = distance < 40 ? "under40" : distance < 50 ? "40-49" : distance < 60 ? "50-59" : "60plus"
        attempts += 1
        distances[band, default: Line()].attempts += 1
        if play.kind == .fieldGoal {
            makes += 1
            distances[band, default: Line()].makes += 1
        }
    }
}

enum RecordVolumeAudit {
    static var games = 0
    static var kicking = KickingTotals()
    static var passing = PassProfile(), receiving = PassProfile()
    static var byPasser: [Int: PassProfile] = [:], byReceiver: [Int: PassProfile] = [:]

    static func reset() {
        games = 0
        kicking = KickingTotals()
        passing = PassProfile()
        receiving = PassProfile()
        byPasser.removeAll(keepingCapacity: true)
        byReceiver.removeAll(keepingCapacity: true)
    }

    static func record(_ game: GameRecord) {
        games += 1
        for (index, play) in game.events.enumerated() {
            kicking.record(game.events, index: index)
            switch play.kind {
            case .completion, .incompletion, .interception:
                if let passer = play.passerID {
                    passing.record(play)
                    byPasser[passer, default: PassProfile()].record(play)
                }
            default: break
            }
            if let target = play.targetID {
                receiving.record(play)
                byReceiver[target, default: PassProfile()].record(play)
            }
        }
    }
}

struct Leader: Encodable {
    let playerID: Int
    let profile: PassProfile
    let primaryClubOpportunities: Int?
}

struct KickingLeader: Encodable {
    let attempts: Int
    let makes: Int
}

struct Season: Encodable {
    let seed: UInt64
    let offset: Int
    let games: Int
    let passing: PassProfile
    let receiving: PassProfile
    let leaders: [String: Leader]
    let kickingLeader: KickingLeader
    let kicking: KickingTotals
    let recordsExceeded: [String: Int]
}

func regularSeason(seed: UInt64, offset: Int, career: Career) -> Season {
    let lines = career.statistics
    let definitions: [(String, KeyPath<PlayerLine, Int>, Int)] = [
        ("passingYards", \.passYards, 5477), ("receptions", \.catches, 149), ("receivingYards", \.receivingYards, 1964)
    ]
    let split = career.teamStatistics ?? [:]
    var leaders: [String: Leader] = [:]
    var recordsExceeded: [String: Int] = [:]
    for (key, metric, record) in definitions {
        guard let leader = lines.max(by: {
            ($0.value[keyPath: metric], -$0.key) < ($1.value[keyPath: metric], -$1.key)
        }) else { preconditionFailure("No season stats") }
        let club = split.filter { $0.value[leader.key] != nil }.max {
            ($0.value[leader.key]?.snaps ?? 0, -$0.key) < ($1.value[leader.key]?.snaps ?? 0, -$1.key)
        }
        let passer = key == "passingYards"
        let opportunities = passer ? \PlayerLine.attempts : \PlayerLine.targets
        let catches = passer ? \PlayerLine.completions : \PlayerLine.catches
        let yards = passer ? \PlayerLine.passYards : \PlayerLine.receivingYards
        guard let profile = (passer ? RecordVolumeAudit.byPasser : RecordVolumeAudit.byReceiver)[leader.key] else {
            preconditionFailure("Missing film for \(key) leader")
        }
        profile.validate(leader.value[keyPath: opportunities], leader.value[keyPath: catches],
                         leader.value[keyPath: yards], key)
        let clubTotal = club.map { $0.value.values.map { $0[keyPath: opportunities] }.reduce(0, +) }
        leaders[key] = Leader(playerID: leader.key, profile: profile, primaryClubOpportunities: clubTotal)
        recordsExceeded[key] = lines.values.filter { $0[keyPath: metric] > record }.count
    }
    guard let kicker = lines.max(by: {
        ($0.value.fieldGoals, -$0.key) < ($1.value.fieldGoals, -$1.key)
    }) else { preconditionFailure("Missing kicking leader") }
    recordsExceeded["fieldGoals"] = lines.values.filter { $0.fieldGoals > 44 }.count
    let kickingLeader = KickingLeader(attempts: kicker.value.fieldGoalAttempts, makes: kicker.value.fieldGoals)
    let passing = RecordVolumeAudit.passing, receiving = RecordVolumeAudit.receiving
    passing.validate(lines.values.map(\.attempts).reduce(0, +), lines.values.map(\.completions).reduce(0, +),
                     lines.values.map(\.passYards).reduce(0, +), "league passing")
    receiving.validate(lines.values.map(\.targets).reduce(0, +), lines.values.map(\.catches).reduce(0, +),
                       lines.values.map(\.receivingYards).reduce(0, +), "league receiving")
    precondition(RecordVolumeAudit.games == 272, "A regular season must contain 272 games")
    let kicking = RecordVolumeAudit.kicking
    precondition(kicking.attempts == lines.values.reduce(0) { $0 + $1.fieldGoalAttempts }, "Field-goal attempts differ from gamebooks")
    precondition(kicking.makes == lines.values.reduce(0) { $0 + $1.fieldGoals }, "Made field goals differ from gamebooks")
    precondition(kicking.distances.values.reduce(0) { $0 + $1.attempts } == kicking.attempts)
    precondition(kicking.distances.values.reduce(0) { $0 + $1.makes } == kicking.makes)
    return Season(seed: seed, offset: offset, games: RecordVolumeAudit.games, passing: passing,
                  receiving: receiving, leaders: leaders, kickingLeader: kickingLeader, kicking: kicking,
                  recordsExceeded: recordsExceeded)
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
        RecordVolumeAudit.reset()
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
