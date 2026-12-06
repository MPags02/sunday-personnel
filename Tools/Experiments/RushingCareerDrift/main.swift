import Foundation

struct SkillShift: Decodable {
    let power, speed, technique, awareness: Double
}

struct ControlRun: Decodable {
    let runs, yards, stuffed, ten, twenty: Int

    func matches(_ actual: RunTotals) -> Bool {
        runs == actual.runs && yards == actual.yards && stuffed == actual.stuffed
            && ten == actual.ten && twenty == actual.twenty
    }
}

struct ReplayInput: Decodable {
    let shift: [String: SkillShift]
    let control: ControlRun
}

struct RunTotals: Encodable {
    var games = 0, runs = 0, yards = 0, stuffed = 0, ten = 0, twenty = 0
    var handoffs = 0, handoffYards = 0

    mutating func record(_ game: GameRecord) {
        games += 1
        for play in game.events {
            guard let type = play.rushingType, type != .kneel, type != .scramble else { continue }
            runs += 1
            yards += play.yards
            if play.yards <= 0 { stuffed += 1 }
            if play.yards >= 10 { ten += 1 }
            if play.yards >= 20 { twenty += 1 }
            if type == .handoff || type == .optionGive {
                handoffs += 1
                handoffYards += play.yards
            }
        }
    }
}

enum RushingSensitivity {
    enum Change: String, CaseIterable {
        case linebackerAwareness, linebackerTechnique, frontLineSkills, backSpeed, blockerPower, combined
    }

    static var sixthSeason: Int?
    static var totals = [String: RunTotals]()
    static var shifts = [String: SkillShift]()

    static func restore(_ club: GameClub, change: Change) -> GameClub {
        var adjusted = club
        for index in adjusted.players.indices {
            var skills = adjusted.players[index].skills
            let position = adjusted.players[index].position
            switch position {
            case .lb:
                let growth = shifts["run defense LB"]!
                if change == .linebackerAwareness || change == .combined {
                    skills.awareness = min(100, max(0, skills.awareness - growth.awareness))
                }
                if change == .linebackerTechnique || change == .combined {
                    skills.technique = min(100, max(0, skills.technique - growth.technique))
                }
            case .edge, .dt:
                if change == .frontLineSkills || change == .combined {
                    let growth = shifts["run defense \(position.rawValue)"]!
                    skills.power = min(100, max(0, skills.power - growth.power))
                    skills.technique = min(100, max(0, skills.technique - growth.technique))
                    skills.awareness = min(100, max(0, skills.awareness - growth.awareness))
                }
            case .rb:
                if change == .backSpeed || change == .combined {
                    let growth = shifts["carrier RB"]!
                    skills.speed = min(100, max(0, skills.speed - growth.speed))
                }
            case .ot, .og, .c:
                if change == .blockerPower || change == .combined {
                    let growth = shifts["blocking OL"]!
                    skills.power = min(100, max(0, skills.power - growth.power))
                }
            default:
                continue
            }
            adjusted.players[index].skills = skills
        }
        return adjusted
    }

    static func measure(_ control: GameRecord, home: GameClub, away: GameClub, seed: UInt64, year: Int, week: Int) throws {
        guard sixthSeason == year, week <= 18 else { return }
        totals["current", default: .init()].record(control)
        for change in Change.allCases {
            var match = try FootballGame(home: restore(home, change: change), away: restore(away, change: change), seed: seed)
            totals[change.rawValue, default: .init()].record(match.finish())
        }
    }
}

struct RecordedCareer: Encodable {
    let seed: UInt64
    let totals: [String: RunTotals]
}

let args = CommandLine.arguments
guard args.count >= 3 else { fatalError("Supply the measured shifts and career seeds") }
let growthBySeed = try JSONDecoder().decode([String: ReplayInput].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in args.dropFirst(2).compactMap(UInt64.init) {
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    let input = growthBySeed[String(seed)]!
    RushingSensitivity.shifts = input.shift
    RushingSensitivity.sixthSeason = career.year + 5
    RushingSensitivity.totals = [:]
    for season in 1...6 {
        for _ in 1...22 { try career.advanceWeek() }
        precondition(career.history.count == season)
        if season == 6 { break }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let player = career.draft?.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: user).high < $1.report(observer: user).high
            }) else { fatalError("The user has a draft pick with no eligible player") }
            try career.chooseProspect(player.id)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
    }
    precondition(RushingSensitivity.totals.count == RushingSensitivity.Change.allCases.count + 1)
    precondition(RushingSensitivity.totals.values.allSatisfy { $0.games == 272 })
    precondition(input.control.matches(RushingSensitivity.totals["current"]!), "The unchanged game reproduced the current published replay")
    let result = RecordedCareer(seed: seed, totals: RushingSensitivity.totals)
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}
