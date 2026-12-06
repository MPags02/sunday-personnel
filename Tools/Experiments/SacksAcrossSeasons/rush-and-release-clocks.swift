import Foundation

struct SackCounts: Codable, Equatable {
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

struct RushReleaseOutcomeBin: Encodable {
    var dropbacks = 0
    var attempts = 0
    var sacks = 0
    var scrambles = 0
    var pressured = 0
    var chartedPressure = 0
    var discards = 0
    var caughtDiscarding = 0
    var throwaways = 0
    var beforeFirstReleaseSacks = 0

    mutating func record(_ play: PlayEvent) {
        dropbacks += 1
        switch play.kind {
        case .sack: sacks += 1
        case .scramble: scrambles += 1
        default: attempts += 1
        }
        guard let pass = play.pass else { return }
        if pass.pressured { pressured += 1 }
        if pass.chartedPressure { chartedPressure += 1 }
        if pass.pressureAction == .discard { discards += 1 }
        if pass.pressureAction == .caughtDiscarding { caughtDiscarding += 1 }
        if pass.result == .thrownAway { throwaways += 1 }
        if pass.sackTiming == .beforeFirstRelease { beforeFirstReleaseSacks += 1 }
    }
}

struct SeasonRushReleaseTiming: Encodable {
    var measured = 0
    var firstFreeMicroseconds = 0
    var firstReleaseMicroseconds = 0
    var plannedReleaseMicroseconds = 0
    var measuredSackContact = 0
    var sackContactLagMicroseconds = 0

    var firstFree: [String: RushReleaseOutcomeBin] = [:]
    var relativeToFirstRelease: [String: RushReleaseOutcomeBin] = [:]
    var relativeToPlannedRelease: [String: RushReleaseOutcomeBin] = [:]

    mutating func record(_ play: PlayEvent) {
        guard let pass = play.pass, let first = pass.auditFirstScheduledRelease,
              let planned = pass.auditPlannedRelease,
              (0...30).contains(pass.pressureTime), (0...30).contains(first), (0...30).contains(planned) else {
            firstFree["Unmeasured", default: .init()].record(play)
            relativeToFirstRelease["Unmeasured", default: .init()].record(play)
            relativeToPlannedRelease["Unmeasured", default: .init()].record(play)
            return
        }

        let free = pass.pressureTime
        precondition(pass.pressured == (free <= planned), "The recorded clock must match the engine's pressure decision")
        measured += 1
        firstFreeMicroseconds += Self.microseconds(free)
        firstReleaseMicroseconds += Self.microseconds(first)
        plannedReleaseMicroseconds += Self.microseconds(planned)
        if play.kind == .sack, pass.pressured, (0...30).contains(pass.actionTime) {
            measuredSackContact += 1
            sackContactLagMicroseconds += Self.microseconds(pass.actionTime - free)
        }

        firstFree[Self.arrivalBand(free), default: .init()].record(play)
        relativeToFirstRelease[Self.marginBand(free - first), default: .init()].record(play)
        relativeToPlannedRelease[Self.marginBand(free - planned), default: .init()].record(play)
    }

    func reconciles(attempts: Int, sacks: Int, scrambles: Int) -> Bool {
        [firstFree, relativeToFirstRelease, relativeToPlannedRelease].allSatisfy { groups in
            groups.values.reduce(0) { $0 + $1.attempts } == attempts
                && groups.values.reduce(0) { $0 + $1.sacks } == sacks
                && groups.values.reduce(0) { $0 + $1.scrambles } == scrambles
                && groups.values.reduce(0) { $0 + $1.dropbacks } == attempts + sacks + scrambles
        }
    }

    private static func microseconds(_ seconds: Double) -> Int {
        Int((seconds * 1_000_000).rounded())
    }

    private static func arrivalBand(_ seconds: Double) -> String {
        switch seconds {
        case ..<1.5: return "Under 1.5 s"
        case ..<2.0: return "1.5 to under 2.0 s"
        case ..<2.5: return "2.0 to under 2.5 s"
        case ..<3.0: return "2.5 to under 3.0 s"
        case ..<4.0: return "3.0 to under 4.0 s"
        default: return "4.0 s or later"
        }
    }

    private static func marginBand(_ seconds: Double) -> String {
        switch seconds {
        case ..<(-0.6): return "Over 0.6 s early"
        case ..<(-0.2): return "Over 0.2 through 0.6 s early"
        case ..<0: return "Up to 0.2 s early"
        case 0: return "At release"
        case ...0.2: return "Up to 0.2 s late"
        case ...0.6: return "Over 0.2 through 0.6 s late"
        default: return "Over 0.6 s late"
        }
    }
}

struct SeasonTotals: Encodable {
    var games = 0
    var scrambles = 0
    var pressuredScrambles = 0
    var total = SackCounts()
    var rushClocks = SeasonRushReleaseTiming()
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
                season.rushClocks.record(play)
                season.scrambles += 1
                if play.pass?.chartedPressure == true { season.pressuredScrambles += 1 }
            case .completion, .incompletion, .interception, .sack:
                let sack = play.kind == .sack
                season.rushClocks.record(play)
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

struct ControlSeason: Decodable {
    let games, scrambles, pressuredScrambles: Int
    let total: SackCounts

    func matches(_ observed: SeasonTotals) -> Bool {
        games == observed.games && scrambles == observed.scrambles
            && pressuredScrambles == observed.pressuredScrambles && total == observed.total
    }
}

guard CommandLine.arguments.count >= 3 else {
    fatalError("Provide the control file and one or more career seeds")
}
let controlURL = URL(fileURLWithPath: CommandLine.arguments[1])
let control = try JSONDecoder().decode([String: ControlSeason].self, from: Data(contentsOf: controlURL))
let arguments = CommandLine.arguments.dropFirst(2)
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
        precondition(season.rushClocks.measured > 10_000, "Missing scheduled-release observations")
        precondition(season.rushClocks.reconciles(attempts: season.total.attempts,
                                                 sacks: season.total.sacks, scrambles: season.scrambles))
        let label = "\(seed)/\(age)"
        precondition(control[label]?.matches(season) == true, "Season differs from the completed control: \(label)")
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
