import Foundation

struct PressureReplayCounts: Codable, Equatable {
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
struct PressureReplayLedger: Codable, Equatable {
    var games = 0
    var scrambles = 0
    var pressuredScrambles = 0
    var total = PressureReplayCounts()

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

struct PressureReplayInput: Decodable {
    let control: [String: PressureReplayLedger]
}

struct PostThreatResults: Encodable, Equatable {
    var decisions = 0
    var awarenessThousandths = 0
    var speedThousandths = 0
    var recognized = 0
    var sacks = 0
    var scrambles = 0
    var discards = 0

    mutating func record(_ game: GameRecord) {
        for play in game.events where play.passerID != nil {
            switch play.kind {
            case .sack, .scramble, .completion, .incompletion, .interception:
                guard let pass = play.pass, let aware = pass.auditRecognitionAwareness,
                      let speed = pass.auditEscapeSpeed, let saw = pass.auditRecognizedPressure else { continue }
                decisions += 1
                awarenessThousandths += Int((aware * 1_000).rounded())
                speedThousandths += Int((speed * 1_000).rounded())
                if saw { recognized += 1 }
                if play.kind == .sack { sacks += 1 }
                if play.kind == .scramble { scrambles += 1 }
                if pass.pressureAction == .discard { discards += 1 }
            default: continue
            }
        }
    }

    var meanAwareness: Double { Double(awarenessThousandths) / (1_000 * Double(decisions)) }
    var meanSpeed: Double { Double(speedThousandths) / (1_000 * Double(decisions)) }
}

struct PressureReplayGame: Encodable, Equatable {
    var ledger = PressureReplayLedger()
    var decisions = PostThreatResults()

    mutating func record(_ game: GameRecord, fixture: Int) {
        ledger.record(game, fixture: fixture)
        decisions.record(game)
    }
}

enum SeasonDisguiseReplay {
    struct FixtureCopy {
        let home, away: GameClub
        let seed: UInt64
        let id: Int
    }

    static var relative = false
    static var recordFixtures = false
    static var season = PressureReplayGame()
    static var fixtures: [FixtureCopy] = []
    static var firstFixture: PressureReplayGame?

    static func observe(_ game: GameRecord, home: GameClub, away: GameClub, seed: UInt64,
                        week: Int, fixture: Int) {
        guard week <= 18 else { return }
        season.record(game, fixture: fixture)
        guard recordFixtures else { return }
        if fixtures.isEmpty {
            var original = PressureReplayGame()
            original.record(game, fixture: fixture)
            firstFixture = original
        }
        fixtures.append(FixtureCopy(home: home, away: away, seed: seed, id: fixture))
    }

    static func play(_ fixture: FixtureCopy, recording result: inout PressureReplayGame) throws {
        var game = try FootballGame(home: fixture.home, away: fixture.away, seed: fixture.seed)
        result.record(game.finish(), fixture: fixture.id)
    }

    static func replay() throws -> PressureReplayGame {
        guard let first = fixtures.first else { fatalError("No recorded fixtures") }
        var original = PressureReplayGame()
        try play(first, recording: &original)
        precondition(original == firstFixture, "Unchanged opening fixture differed")
        relative = true
        defer { relative = false }
        var revised = PressureReplayGame()
        for fixture in fixtures { try play(fixture, recording: &revised) }
        precondition(revised.ledger.games == 272 && revised.decisions.decisions > 0)
        return revised
    }
}

struct DisguiseReplayResult: Encodable {
    let seed: UInt64
    let age: Int
    let original, relative: PressureReplayGame
}

guard CommandLine.arguments.count >= 3 else { fatalError("Provide the control file and career seeds") }
let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let inputs = try JSONDecoder().decode([String: PressureReplayInput].self, from: Data(contentsOf: inputURL))
let seeds = CommandLine.arguments.dropFirst(2)
guard seeds.allSatisfy({ UInt64($0) != nil }) else { fatalError("Invalid career seed") }
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in seeds.compactMap(UInt64.init) {
    guard let input = inputs[String(seed)] else { fatalError("Missing control for career \(seed)") }
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for age in 1...6 {
        SeasonDisguiseReplay.season = .init()
        SeasonDisguiseReplay.fixtures = []
        SeasonDisguiseReplay.firstFixture = nil
        SeasonDisguiseReplay.recordFixtures = age == 1 || age == 6
        for _ in 1...22 { try career.advanceWeek() }
        let observed = SeasonDisguiseReplay.season
        precondition(career.history.count == age && observed.ledger.games == 272)
        precondition(observed.ledger == input.control[String(age)], "Control differs for career \(seed), age \(age)")
        if SeasonDisguiseReplay.recordFixtures {
            let candidate = try SeasonDisguiseReplay.replay()
            let row = DisguiseReplayResult(seed: seed, age: age, original: observed, relative: candidate)
            print(String(decoding: try encoder.encode(row), as: UTF8.self))
        }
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
