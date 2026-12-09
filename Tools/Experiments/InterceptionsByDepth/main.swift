import Foundation
@testable import PersonnelCore

struct Targets: Encodable {
    var attempts = 0
    var completions = 0
    var interceptions = 0
    var thrownUnderPressure = 0
    var breakups = 0
    var markerInterceptionAttempts = 0
    var markerInterceptions = 0
    var interceptionsWithOtherChartedArrival = 0
    var interceptionsWithoutChartedArrival = 0
    var interceptionsWithReturnYards = 0
    var unseenMarkerInterceptions = 0
    var unseenUnchartedMarkerInterceptions = 0

    mutating func record(_ snap: PlayEvent, pass: PassEvidence) {
        attempts += 1
        if pass.pressured { thrownUnderPressure += 1 }
        if snap.kind == .completion { completions += 1 }
        if pass.breakupByID != nil { breakups += 1 }
        if pass.interceptionAttemptID != nil { markerInterceptionAttempts += 1 }
        guard snap.kind == .interception else { return }
        interceptions += 1
        if snap.returnYards != nil { interceptionsWithReturnYards += 1 }
        if pass.interceptionStart?.drove == false {
            unseenMarkerInterceptions += 1
            if pass.catchPointDefenderID == nil && pass.screen == nil { unseenUnchartedMarkerInterceptions += 1 }
        }
        if pass.interceptionAttemptID != nil {
            markerInterceptions += 1
        } else if pass.catchPointDefenderID != nil {
            interceptionsWithOtherChartedArrival += 1
        } else {
            interceptionsWithoutChartedArrival += 1
        }
    }
}

struct Calendar: Encodable {
    let seed: UInt64
    let fixtureOrder: [[Int]]
    let rosterOrder: [[Int]]
    var games = 0
    var points = 0
    var officialAttempts = 0
    var officialInterceptions = 0
    var interceptionsWithoutNamedTargetAndDepth = 0
    var targetsByDepth: [String: Targets] = [:]
    var fieldTargetsByDepth: [String: Targets] = [:]
    var targetsByDepthAndRead: [String: [String: Targets]] = [:]
    var targetsByDepthAndWindow: [String: [String: Targets]] = [:]

    mutating func record(_ game: GameRecord) {
        games += 1
        points += game.homePoints + game.awayPoints
        officialAttempts += game.players.values.reduce(0) { $0 + $1.attempts }
        let gameInterceptions = game.players.values.reduce(0) { $0 + $1.interceptions }
        officialInterceptions += gameInterceptions
        var eventInterceptions = 0
        // A two-point try is nested inside the scoring snap. The scoring pass still counts.
        for snap in game.events where snap.passerID != nil {
            guard [.completion, .incompletion, .interception].contains(snap.kind) else { continue }
            if snap.kind == .interception { eventInterceptions += 1 }
            guard snap.targetID != nil, let pass = snap.pass, let air = pass.targetAirYards else {
                if snap.kind == .interception { interceptionsWithoutNamedTargetAndDepth += 1 }
                continue
            }
            let depth = depthBand(air)
            targetsByDepth[depth, default: Targets()].record(snap, pass: pass)
            if air < 100 - snap.spot {
                fieldTargetsByDepth[depth, default: Targets()].record(snap, pass: pass)
            }
            let read = readName(pass)
            targetsByDepthAndRead[depth, default: [:]][read, default: Targets()].record(snap, pass: pass)
            let window = pass.targetOpen.map { $0 ? "open" : "closed" } ?? "unknown"
            targetsByDepthAndWindow[depth, default: [:]][window, default: Targets()].record(snap, pass: pass)
        }
        guard eventInterceptions == gameInterceptions else {
            fputs("Seed \(seed), game \(games): \(eventInterceptions) interception events and \(gameInterceptions) quarterback interceptions.\n", stderr)
            exit(1)
        }
    }
}

func depthBand(_ air: Int) -> String {
    switch air {
    case ..<0: "behind line"
    case 0...5: "0-5"
    case 6...9: "6-9"
    case 10...12: "10-12"
    case 13...19: "13-19"
    default: "20+"
    }
}

func readName(_ pass: PassEvidence) -> String {
    if pass.screen != nil { return "screen" }
    if pass.target == .outlet { return "outlet" }
    return pass.secondRead?.targeted == true ? "second read" : "first read"
}

func usage() -> Never {
    fputs("Usage: interceptions-by-depth [--qb-technique-shift POINTS] SEED [SEED ...]\n", stderr)
    exit(2)
}

var arguments = CommandLine.arguments.dropFirst()
var techniqueShift = 0.0
if arguments.first == "--qb-technique-shift" {
    guard let shift = arguments.dropFirst().first.flatMap(Double.init), shift.isFinite, (-20...20).contains(shift) else {
        usage()
    }
    techniqueShift = shift
    arguments = arguments.dropFirst(2)
}
let seeds = arguments.compactMap(UInt64.init)
guard !seeds.isEmpty, seeds.count == arguments.count, Set(seeds).count == seeds.count else { usage() }
let calendars = try seeds.map { seed in
    let season = Career(seed: seed)
    var clubs = season.clubs
    if techniqueShift != 0 {
        for index in clubs.indices {
            for player in clubs[index].players.indices where clubs[index].players[player].position == .qb {
                let technique = clubs[index].players[player].skills.technique
                clubs[index].players[player].skills.technique = max(1, min(99, technique + techniqueShift))
            }
        }
    }
    let fixtures = season.schedule.filter { $0.week <= 18 }
    let fixtureOrder = fixtures.map { [$0.id, $0.week, $0.home, $0.away] }
    let rosterOrder = clubs.map { [$0.id] + $0.players.map(\.id) }
    var sample = Calendar(seed: seed, fixtureOrder: fixtureOrder, rosterOrder: rosterOrder)
    for fixture in fixtures {
        let gameSeed = seed &* 1_000_003 &+ UInt64(fixture.id) &* 53
        var game = try FootballGame(home: clubs[fixture.home], away: clubs[fixture.away], seed: gameSeed)
        sample.record(game.finish())
    }
    precondition(sample.games == 272, "The regular-season schedule is incomplete")
    return sample
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(calendars))
FileHandle.standardOutput.write(Data([10]))
