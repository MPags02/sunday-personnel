import Foundation
import PersonnelCore

struct Calendar: Encodable {
    let seed: UInt64
    let fixtures: [[Int]]
    let rosters: [[Int]]
    var games = 0
    var incompletions = 0
    var throwaways = 0
    var spikes = 0
    var drops = 0
    var creditedIncompletions = 0
    var tippedInterceptions = 0
    var interceptions = 0
    var defendedPlays = 0
    var breakupsByPosition: [String: Int] = [:]
    var breakupsByContact: [String: Int] = [:]
    var incompletionsByDepth: [String: Int] = [:]
    var breakupsByDepth: [String: Int] = [:]

    mutating func record(_ game: GameRecord, fixtureID: Int, positions: [Int: Position]) {
        let context = "seed \(seed), fixture \(fixtureID)"
        var breakupEvents: [Int: Int] = [:]
        var interceptionEvents: [Int: Int] = [:]
        var incompletionEvents = 0
        for play in game.events {
            if play.kind == .incompletion {
                if play.passerID != nil { incompletionEvents += 1 }
                if play.spike == true { spikes += 1 }
                if play.pass?.result == .thrownAway { throwaways += 1 }
                if play.pass?.drop == true { drops += 1 }
                if let band = targetDepth(play) { incompletionsByDepth[band, default: 0] += 1 }
            }
            if play.kind == .interception, let defender = play.defenderID {
                interceptionEvents[defender, default: 0] += 1
                if let tip = play.pass?.lineDeflection, tip.batterID != defender {
                    let film = play.film(name: { String($0) })
                    precondition(film.chart.contains {
                        $0.label == "Tipped at the line" && $0.value == String(tip.batterID)
                    }, "Missing tipped-pass film, \(context), snap \(play.id)")
                    breakupEvents[tip.batterID, default: 0] += 1
                    tippedInterceptions += 1
                }
            }
            let recordedBreakup = play.kind == .incompletion ? play.pass?.breakupByID : nil
            let defense = play.offenseID == game.homeID ? game.awayID : game.homeID
            let defenseCredit = BoxStat.passesDefended.contribution(play, for: defense)
            let expectedCredit = recordedBreakup != nil || (play.kind == .interception && play.defenderID != nil)
            precondition(defenseCredit == (expectedCredit ? 1 : nil), "Passes defended mismatch, \(context), snap \(play.id)")
            defendedPlays += defenseCredit ?? 0
            guard let defender = recordedBreakup else { continue }
            guard let pass = play.pass, let contact = pass.breakupContact else {
                fatalError("No contact evidence, \(context), snap \(play.id)")
            }
            let film = play.film(name: { String($0) })
            precondition(pass.result == .incomplete && pass.drop != true && play.passerID != nil &&
                         play.defensiveUnit.contains(defender) && film.credits.contains {
                             $0.label == "Breakup" && $0.value == String(defender)
                         }, "Breakup identity or outcome mismatch, \(context), snap \(play.id)")
            breakupEvents[defender, default: 0] += 1
            creditedIncompletions += 1
            breakupsByContact[contact.rawValue, default: 0] += 1
            if let band = targetDepth(play) { breakupsByDepth[band, default: 0] += 1 }
        }
        let officialBreakups = game.players.compactMapValues(\.passBreakups)
        let officialInterceptions = game.players.compactMapValues(\.interceptionsMade)
        let officialIncompletions = game.players.values.reduce(0) { count, line in
            count + line.attempts - line.completions - line.interceptions
        }
        let thrownInterceptions = game.players.values.reduce(0) { $0 + $1.interceptions }
        precondition(breakupEvents == officialBreakups && interceptionEvents == officialInterceptions &&
                     thrownInterceptions == officialInterceptions.values.reduce(0, +) &&
                     incompletionEvents == officialIncompletions, "Official lines mismatch, \(context)")
        for (player, count) in officialBreakups {
            guard let position = positions[player] else { fatalError("Unknown defender \(player), \(context)") }
            breakupsByPosition[position.rawValue, default: 0] += count
        }
        games += 1
        incompletions += officialIncompletions
        interceptions += thrownInterceptions
    }
}

func targetDepth(_ play: PlayEvent) -> String? {
    guard play.targetID != nil, let air = play.pass?.targetAirYards else { return nil }
    switch air {
    case ..<0: return "behind"
    case ..<10: return "short"
    case ..<20: return "intermediate"
    default: return "deep"
    }
}

let arguments = CommandLine.arguments.dropFirst()
let seeds = arguments.compactMap(UInt64.init)
guard !seeds.isEmpty, seeds.count == arguments.count, Set(seeds).count == seeds.count else {
    fputs("Usage: pass-breakup-release SEED [SEED ...]\n", stderr)
    exit(2)
}

let calendars = try seeds.map { seed in
    let career = Career(seed: seed)
    let clubs = career.clubs
    let schedule = career.schedule.filter { $0.week <= 18 }
    let fixtures = schedule.map { [$0.id, $0.week, $0.home, $0.away] }
    let rosters = clubs.map { [$0.id] + $0.players.map(\.id) }
    let positions = Dictionary(uniqueKeysWithValues: clubs.flatMap(\.players).map { ($0.id, $0.position) })
    var calendar = Calendar(seed: seed, fixtures: fixtures, rosters: rosters)
    for fixture in schedule {
        let gameSeed = seed &* 1_000_003 &+ UInt64(fixture.id) &* 53
        var game = try FootballGame(home: clubs[fixture.home], away: clubs[fixture.away], seed: gameSeed)
        calendar.record(game.finish(), fixtureID: fixture.id, positions: positions)
    }
    precondition(calendar.games == 272, "The regular-season schedule is incomplete")
    return calendar
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(calendars))
FileHandle.standardOutput.write(Data([10]))
