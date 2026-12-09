import Foundation

struct RunOutcomes: Encodable {
    var carries = 0, yards = 0, touchdowns = 0
    var noGain = 0, gainsOfFive = 0, gainsOfFiveScored = 0
    var chartedAtOrBehindLine = 0
    var fumblesLost = 0

    mutating func add(_ play: PlayEvent) {
        let touchdown = play.points >= 6 && play.scoringTeam == play.offenseID && play.contactFumble == nil
        carries += 1
        yards += play.yards
        if touchdown { touchdowns += 1 }
        if play.yards <= 0 { noGain += 1 }
        if play.yards >= 5 {
            gainsOfFive += 1
            if touchdown { gainsOfFiveScored += 1 }
        }
        if let contact = play.runRead?.firstContact?.yardsFromLine, contact <= 0 { chartedAtOrBehindLine += 1 }
        if play.contactFumble?.lost == true || play.kind == .fumble { fumblesLost += 1 }
    }
}

struct RaceOutcomes: Encodable {
    var races = 0, projectedTouchdowns = 0
    var noEligiblePursuitBeforeProjectedTouchdown = 0
}

struct GoalLineSupportOutcomes: Encodable {
    var fittedRaces = 0, supportFirst = 0, jointWraps = 0
}

struct ShortFieldSeason: Encodable {
    var games = 0, points = 0
    var designedRuns: [Int: RunOutcomes] = [:]
    var runsByType: [Int: [String: RunOutcomes]] = [:]
    var handoffContact: [Int: [String: RunOutcomes]] = [:]
    var breakawayRaces: [Int: RaceOutcomes] = [:]
    var goalLineSupport: [Int: GoalLineSupportOutcomes] = [:]
}

enum ShortFieldRunReplay {
    static var regularWeek = false
    static var report = ShortFieldSeason()

    static func record(_ game: GameRecord) {
        report.games += 1
        report.points += game.homePoints + game.awayPoints
        for play in game.events {
            let toGoal = 100 - play.spot
            guard (1...20).contains(toGoal), let type = play.rushingType,
                  type != .scramble, type != .kneel else { continue }
            report.designedRuns[toGoal, default: .init()].add(play)
            report.runsByType[toGoal, default: [:]][type.rawValue, default: .init()].add(play)
            if type == .handoff {
                let contact = play.runRead?.firstContact ?? play.receiverMotion?.firstContact
                let cut: String
                if play.receiverMotion?.handoff == true {
                    cut = "jet handoff"
                } else if let contact {
                    cut = contact.escaped ? "escaped first contact" : "held at first contact"
                } else {
                    cut = "no charted contact"
                }
                report.handoffContact[toGoal, default: [:]][cut, default: .init()].add(play)
            }
        }
    }

    static func recordGoalLineSupport(toGoal: Int, supportFirst: Bool, jointWrap: Bool) {
        guard regularWeek else { return }
        report.goalLineSupport[toGoal, default: .init()].fittedRaces += 1
        if supportFirst { report.goalLineSupport[toGoal, default: .init()].supportFirst += 1 }
        if jointWrap { report.goalLineSupport[toGoal, default: .init()].jointWraps += 1 }
    }

    static func recordRace(toGoal: Int, projectedGain: Double, activationSteps: Int) {
        guard regularWeek, (1...20).contains(toGoal) else { return }
        report.breakawayRaces[toGoal, default: .init()].races += 1
        if projectedGain.rounded() >= Double(toGoal) {
            report.breakawayRaces[toGoal, default: .init()].projectedTouchdowns += 1
            if activationSteps == 0 {
                report.breakawayRaces[toGoal, default: .init()].noEligiblePursuitBeforeProjectedTouchdown += 1
            }
        }
    }
}

struct SeasonRecord: Encodable {
    let seed: UInt64
    let season: Int
    let report: ShortFieldSeason
}

let seeds = CommandLine.arguments.dropFirst().compactMap(UInt64.init)
precondition(!seeds.isEmpty && seeds.count == CommandLine.arguments.count - 1)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in seeds {
    var career = Career(seed: seed)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for season in 1...4 {
        ShortFieldRunReplay.report = ShortFieldSeason()
        for _ in 1...22 {
            ShortFieldRunReplay.regularWeek = (1...18).contains(career.week)
            try career.advanceWeek()
        }
        ShortFieldRunReplay.regularWeek = false
        precondition(career.history.count == season && ShortFieldRunReplay.report.games == 272)
        let result = SeasonRecord(seed: seed, season: season, report: ShortFieldRunReplay.report)
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
        if season == 4 { break }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let player = career.draft?.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: club).high < $1.report(observer: club).high
            }) else { fatalError("No eligible draft pick") }
            try career.chooseProspect(player.id)
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }
}
