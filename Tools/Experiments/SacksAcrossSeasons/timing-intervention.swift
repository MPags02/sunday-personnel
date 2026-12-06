import Foundation

struct SackInterventionCounts: Codable, Equatable {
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

/// All observed attempts and sacks must agree with the official box for this fixture.
struct SackInterventionGame: Codable, Equatable {
    var games = 0
    var scrambles = 0
    var pressuredScrambles = 0
    var total = SackInterventionCounts()

    mutating func record(_ game: GameRecord, fixture: Int) {
        games += 1
        let before = total
        for play in game.events where play.passerID != nil {
            switch play.kind {
            case .scramble:
                scrambles += 1
                if play.pass?.chartedPressure == true { pressuredScrambles += 1 }
            case .completion, .incompletion, .interception, .sack:
                total.record(play, sack: play.kind == .sack)
            default: continue
            }
        }
        let attempts = game.players.values.reduce(0) { $0 + $1.attempts }
        let sacks = game.players.values.reduce(0) { $0 + $1.sacksTaken }
        precondition(total.attempts - before.attempts == attempts && total.sacks - before.sacks == sacks,
                     "Official attempts or sacks differ from the box for fixture \(fixture)")
    }
}

struct SackInterventionInput: Decodable {
    let releaseShift: Double
    let contactShift: Double
    let control: [String: SackInterventionGame]
}

enum SeasonSackIntervention {
    enum Arm: String, CaseIterable {
        case release, pocketContact, combined
    }

    static var releaseShift = 0.0
    static var contactShift = 0.0
    static var sixthSeason = 0
    static var input: SackInterventionInput?
    static var season = SackInterventionGame()
    static var variants: [String: SackInterventionGame] = [:]

    /// Applied only after the defender has come free. He cannot make contact before that point.
    static func shiftedContact(_ contact: Double, freeAt: Double) -> Double {
        contactShift == 0 ? contact : max(freeAt, contact + contactShift)
    }

    static func observe(_ game: GameRecord, home: GameClub, away: GameClub, seed: UInt64,
                        year: Int, week: Int, fixture: Int) throws {
        guard week <= 18 else { return }
        season.record(game, fixture: fixture)
        guard year == sixthSeason, let input else { return }
        if season.games == 1 {
            var baseline = try FootballGame(home: home, away: away, seed: seed)
            var replayed = SackInterventionGame(), original = SackInterventionGame()
            replayed.record(baseline.finish(), fixture: fixture)
            original.record(game, fixture: fixture)
            precondition(replayed == original, "Unchanged same-fixture replay must reproduce the career")
        }
        for arm in Arm.allCases {
            releaseShift = arm == .pocketContact ? 0 : input.releaseShift
            contactShift = arm == .release ? 0 : input.contactShift
            defer {
                releaseShift = 0
                contactShift = 0
            }
            var replay = try FootballGame(home: home, away: away, seed: seed)
            variants[arm.rawValue, default: .init()].record(replay.finish(), fixture: fixture)
        }
    }
}

struct SackTimingExperimentResult: Encodable {
    let seed: UInt64
    let releaseShift: Double
    let contactShift: Double
    let first: SackInterventionGame
    let sixth: SackInterventionGame
    let variants: [String: SackInterventionGame]
}

guard CommandLine.arguments.count >= 3 else {
    fatalError("Provide the control file and one or more career seeds")
}
let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let inputs = try JSONDecoder().decode([String: SackInterventionInput].self, from: Data(contentsOf: inputURL))
let seeds = CommandLine.arguments.dropFirst(2)
guard seeds.allSatisfy({ UInt64($0) != nil }) else { fatalError("Invalid career seed") }
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in seeds.compactMap(UInt64.init) {
    guard let input = inputs[String(seed)] else { fatalError("No control for career \(seed)") }
    guard let first = input.control["1"], let sixth = input.control["6"] else {
        fatalError("Missing opening or sixth-season control")
    }
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    SeasonSackIntervention.input = input
    SeasonSackIntervention.sixthSeason = career.year + 5
    SeasonSackIntervention.variants = [:]
    for age in 1...6 {
        SeasonSackIntervention.season = .init()
        for _ in 1...22 { try career.advanceWeek() }
        let control = SeasonSackIntervention.season
        precondition(career.history.count == age && control.games == 272)
        precondition(control == input.control[String(age)], "Control differs for career \(seed), age \(age)")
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
    let variants = SeasonSackIntervention.variants
    precondition(variants.count == SeasonSackIntervention.Arm.allCases.count)
    precondition(variants.values.allSatisfy { $0.games == 272 })
    let result = SackTimingExperimentResult(seed: seed, releaseShift: input.releaseShift, contactShift: input.contactShift,
                                            first: first, sixth: sixth, variants: variants)
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}
