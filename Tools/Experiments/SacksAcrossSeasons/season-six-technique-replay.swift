import Foundation

struct ObservedCounts: Codable, Equatable {
    var games = 0
    var passAttempts = 0
    var sacksTaken = 0
    var chartedDropbacks = 0
}

struct CareerInput: Decodable {
    let techniqueGrowth: [String: Double]
    let control: ObservedCounts
    let seasonOne: ObservedCounts
}

struct ReplayTotals: Encodable {
    var counts = ObservedCounts()
    var pressuredDropbacks = 0

    mutating func record(_ game: GameRecord) {
        counts.games += 1
        for line in game.players.values {
            counts.passAttempts += line.attempts
            counts.sacksTaken += line.sacksTaken
        }
        for play in game.events {
            guard let pass = play.pass else { continue }
            counts.chartedDropbacks += 1
            if pass.pressured { pressuredDropbacks += 1 }
        }
    }
}

enum SackTechniqueReplay {
    enum Arm: String, CaseIterable {
        case passers, protection, rush, combined

        static func group(for position: Position) -> Self? {
            switch position {
            case .qb: return .passers
            case .ot, .og, .c: return .protection
            case .edge, .dt, .lb: return .rush
            default: return nil
            }
        }
    }

    static var sixthSeason: Int?
    static var techniqueGrowth: [String: Double] = [:]
    static var totals: [String: ReplayTotals] = [:]

    static func adjusted(_ club: GameClub, for arm: Arm) -> GameClub {
        var result = club
        for index in result.players.indices {
            let position = result.players[index].position
            guard let group = Arm.group(for: position), arm == .combined || arm == group else { continue }
            let growth = techniqueGrowth[position.rawValue]!
            let technique = result.players[index].skills.technique - growth
            result.players[index].skills.technique = min(100, max(0, technique))
        }
        return result
    }

    static func measure(_ control: GameRecord, home: GameClub, away: GameClub, seed: UInt64, year: Int, week: Int) throws {
        guard year == sixthSeason, week <= 18 else { return }
        totals["current", default: .init()].record(control)
        for arm in Arm.allCases {
            var replay = try FootballGame(home: adjusted(home, for: arm), away: adjusted(away, for: arm), seed: seed)
            totals[arm.rawValue, default: .init()].record(replay.finish())
        }
    }
}

struct CareerReplay: Encodable {
    let seed: UInt64
    let seasonOne: ObservedCounts
    let totals: [String: ReplayTotals]
}

let arguments = CommandLine.arguments
guard arguments.count >= 3, arguments.dropFirst(2).allSatisfy({ UInt64($0) != nil }) else {
    fatalError("Usage: replay INPUT.json SEED [SEED ...]")
}
let inputs = try JSONDecoder().decode([String: CareerInput].self, from: Data(contentsOf: URL(fileURLWithPath: arguments[1])))
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in arguments.dropFirst(2).compactMap(UInt64.init) {
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    guard let input = inputs[String(seed)] else { fatalError("Missing observed control for seed \(seed)") }
    precondition(Set(input.techniqueGrowth.keys) == ["QB", "OT", "OG", "C", "EDGE", "DT", "LB"])
    precondition(input.techniqueGrowth.values.allSatisfy(\.isFinite))
    SackTechniqueReplay.techniqueGrowth = input.techniqueGrowth
    SackTechniqueReplay.sixthSeason = career.year + 5
    SackTechniqueReplay.totals = [:]
    for season in 1...6 {
        for _ in 1...22 { try career.advanceWeek() }
        precondition(career.history.count == season)
        if season == 6 { break }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let board = career.draft, let prospect = board.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: user).high < $1.report(observer: user).high
            }) else { fatalError("The user has a draft pick with no eligible player") }
            try career.chooseProspect(prospect.id)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
    }
    let totals = SackTechniqueReplay.totals
    precondition(totals.count == SackTechniqueReplay.Arm.allCases.count + 1)
    precondition(totals.values.allSatisfy { $0.counts.games == 272 })
    precondition(totals["current"]?.counts == input.control,
                 "Seed \(seed) did not reproduce the official attempts, sacks and charted pass plays")
    let result = CareerReplay(seed: seed, seasonOne: input.seasonOne, totals: totals)
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}
