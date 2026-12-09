import Foundation
@testable import PersonnelCore

struct Counts: Encodable {
    var completions = 0
    var tackled = 0
    var assisted = 0
    var wentOut = 0
    var safetyAssists = 0

    mutating func record(_ play: PlayEvent, positions: [Int: Position]) {
        completions += 1
        if play.ranOutOfBounds == true { wentOut += 1 }
        guard let tackle = play.tackle else { return }
        tackled += 1
        guard let helper = tackle.assistID else { return }
        assisted += 1
        if positions[helper] == .s { safetyAssists += 1 }
    }
}

struct Calendar: Encodable {
    let seed: UInt64
    let fixtures: [[Int]]
    let rosters: [[Int]]
    var games = 0
    var bands: [String: Counts] = [:]
    var coverageBands: [String: Counts] = [:]

    mutating func record(_ game: GameRecord, fixture: Int, positions: [Int: Position]) {
        let context = "seed \(seed), fixture \(fixture)"
        var tally: [Int: Int] = [:]
        for play in game.events {
            if let tackle = play.tackle, play.tackleEligible, play.kind != .punt {
                tally[tackle.playerID, default: 0] += 1
                if let helper = tackle.assistID { tally[helper, default: 0] += 1 }
            }
            guard play.kind == .completion, play.scoringTeam == nil, play.contactFumble == nil,
                  let air = play.pass?.targetAirYards else { continue }
            if let tackle = play.tackle {
                precondition(play.tackleEligible && play.defensiveUnit.contains(tackle.playerID),
                             "Uncredited reception tackle, \(context), snap \(play.id)")
                if let assist = tackle.assistID {
                    precondition(assist != tackle.playerID && play.defensiveUnit.contains(assist) && positions[assist] != nil,
                                 "Unknown second tackler, \(context), snap \(play.id)")
                }
            }
            let depth = band(air)
            bands[depth, default: Counts()].record(play, positions: positions)
            if (20..<30).contains(air) {
                let coverage = play.coverage?.rawValue ?? "Uncharted"
                coverageBands["\(depth) · \(coverage)", default: Counts()].record(play, positions: positions)
            }
        }
        let lines = game.players.compactMapValues { line -> Int? in
            guard let tackle = line.recordedTackles else { return nil }
            let count = tackle.solo + tackle.withAssist + tackle.assists
            return count > 0 ? count : nil
        }
        precondition(tally == lines, "Tackle events disagree with player lines, \(context)")
        games += 1
    }
}

func band(_ air: Int) -> String {
    switch air {
    case ..<0: return "behind line"
    case 0..<5: return "0–4"
    case 5..<10: return "5–9"
    case 10..<15: return "10–14"
    case 15..<20: return "15–19"
    case 20..<25: return "20–24"
    case 25..<30: return "25–29"
    case 30..<40: return "30–39"
    default: return "40+"
    }
}

let arguments = CommandLine.arguments.dropFirst()
let seeds = arguments.compactMap(UInt64.init)
guard !seeds.isEmpty, seeds.count == arguments.count, Set(seeds).count == seeds.count else {
    fputs("Usage: reception-help-release SEED [SEED ...]\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for seed in seeds {
    let clubs = Career(seed: seed).clubs
    let rosters = clubs.map { [$0.id] + $0.players.map(\.id) }
    let positions = Dictionary(uniqueKeysWithValues: clubs.flatMap(\.players).map { ($0.id, $0.position) })
    // Preserve the original #440 matchup rotation and draws.
    let fixtures = (0..<272).map { index -> [Int] in
        let home = index % clubs.count
        let away = (home + 1 + index / clubs.count) % clubs.count
        return [index, home, away]
    }
    var calendar = Calendar(seed: seed, fixtures: fixtures, rosters: rosters)
    for fixture in fixtures {
        let index = fixture[0]
        let gameSeed = seed &* 1000 &+ UInt64(index)
        var game = try FootballGame(home: clubs[fixture[1]], away: clubs[fixture[2]], seed: gameSeed)
        calendar.record(game.finish(), fixture: index, positions: positions)
    }
    print(String(decoding: try encoder.encode(calendar), as: UTF8.self))
}
