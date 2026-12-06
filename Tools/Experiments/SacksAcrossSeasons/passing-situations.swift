import Foundation

struct SackCounts: Encodable {
    var attempts = 0
    var sacks = 0
    var charted = 0
    var pressured = 0
    var pressuredSacks = 0
    var timedReleases = 0
    var releaseMicroseconds = 0

    mutating func record(_ play: PlayEvent, sack: Bool) {
        if sack { sacks += 1 } else { attempts += 1 }
        guard let pass = play.pass else { return }
        charted += 1
        if pass.chartedPressure {
            pressured += 1
            if sack { pressuredSacks += 1 }
        }
        if !sack, play.spike != true, pass.actionTime.isFinite, (0...15).contains(pass.actionTime) {
            timedReleases += 1
            releaseMicroseconds += Int((1_000_000 * pass.actionTime).rounded())
        }
    }
}

struct SeasonTotals: Encodable {
    var games = 0
    var scrambles = 0
    var pressuredScrambles = 0
    var total = SackCounts()
    var situations: [String: SackCounts] = [:]
    var passerClubs: [String: SackCounts] = [:]
}

enum PassingSituations {
    static var season = SeasonTotals()

    static func situation(_ play: PlayEvent) -> String {
        if play.spike == true { return "Spike" }
        let formation = play.emptyBackfield ? "Empty" : play.offensivePersonnel ?? "Uncharted"
        let down = play.down <= 2 ? "Early down" : "Late down"
        let distance: String
        switch play.toGo {
        case ...3: distance = "1–3 yards"
        case 4...6: distance = "4–6 yards"
        default: distance = "7 or more yards"
        }
        return [down, distance, formation, play.attack?.rawValue ?? "Uncharted"].joined(separator: "|")
    }

    static func record(_ game: GameRecord, fixture: Int) {
        season.games += 1
        var official = SackCounts()
        for play in game.events {
            guard let passer = play.passerID else { continue }
            switch play.kind {
            case .scramble:
                season.scrambles += 1
                if play.pass?.chartedPressure == true { season.pressuredScrambles += 1 }
            case .completion, .incompletion, .interception, .sack:
                let sack = play.kind == .sack
                official.record(play, sack: sack)
                season.total.record(play, sack: sack)
                season.situations[situation(play), default: .init()].record(play, sack: sack)
                let playerClub = "\(passer)|\(play.offenseID)"
                season.passerClubs[playerClub, default: .init()].record(play, sack: sack)
            default:
                continue
            }
        }
        let boxAttempts = game.players.values.reduce(0) { $0 + $1.attempts }
        let boxSacks = game.players.values.reduce(0) { $0 + $1.sacksTaken }
        precondition(official.attempts == boxAttempts && official.sacks == boxSacks,
                     "Fixture \(fixture) event totals \(official.attempts)/\(official.sacks) differ from box \(boxAttempts)/\(boxSacks)")
    }
}

struct RecordedSeason: Encodable {
    let seed: UInt64
    let year: Int
    let total: SeasonTotals
}

let arguments = CommandLine.arguments.dropFirst()
guard !arguments.isEmpty, arguments.allSatisfy({ UInt64($0) != nil }) else {
    fatalError("Provide one or more career seeds")
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in arguments.compactMap(UInt64.init) {
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for age in 1...6 {
        PassingSituations.season = .init()
        for _ in 1...22 { try career.advanceWeek() }
        let season = PassingSituations.season
        precondition(career.history.count == age && season.games == 272)
        precondition(season.situations.values.reduce(0) { $0 + $1.attempts } == season.total.attempts)
        precondition(season.situations.values.reduce(0) { $0 + $1.sacks } == season.total.sacks)
        precondition(season.passerClubs.values.reduce(0) { $0 + $1.sacks } == season.total.sacks)
        let result = RecordedSeason(seed: seed, year: age, total: season)
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
        if age == 6 { break }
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
}
