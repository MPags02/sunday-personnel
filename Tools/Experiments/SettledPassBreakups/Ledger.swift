import Foundation

struct BreakupCalendar: Encodable {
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
