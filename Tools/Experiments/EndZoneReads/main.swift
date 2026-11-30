import Foundation
@testable import PersonnelCore

// Uses ordinary generated clubs, coaching staffs, formations and all on-field actions.
// Every pass call is in the first denominator, including sacks, throwaways and scrambles.
struct Band {
    var dropbacks = 0, targetedThrows = 0, beyond = 0, firstPattern = 0, firstDownfield = 0
    var reachedSecond = 0, atBall = 0, pressured = 0, completedBeyond = 0
    mutating func record(_ event: PlayEvent, pass: PassEvidence) {
        dropbacks += 1
        if pass.pressured { pressured += 1 }
        if pass.lookedDeep { firstDownfield += 1 }
        if pass.firstVerticalPattern != nil { firstPattern += 1 }
        if pass.secondRead?.open != nil { reachedSecond += 1 }
        guard let air = pass.targetAirYards, event.targetID != nil else { return }
        targetedThrows += 1
        if air > 100 - event.spot {
            beyond += 1
            if pass.catchPointDefenderID != nil { atBall += 1 }
            if event.kind == .completion { completedBeyond += 1 }
        }
    }
}
var counts = [Band](repeating: Band(), count: 3)
for universe in UInt64(64511)...64514 {
    let clubs = Career(seed: universe).clubs
    for gameNumber in 0..<128 {
        let home = gameNumber % 32
        let away = (home + 1 + gameNumber / 32 * 3) % 32
        var game = try FootballGame(home: clubs[home], away: clubs[away], seed: universe * 1000 + UInt64(gameNumber))
        for event in game.finish().events where event.quarter <= 4 {
            let goal = 100 - event.spot
            let index: Int
            switch goal {
            case 6...10: index = 0
            case 11...20: index = 1
            case 22...40: index = 2
            default: continue
            }
            if let pass = event.pass { counts[index].record(event, pass: pass) }
        }
    }
}
for (i, count) in counts.enumerated() {
    print(["6–10", "11–20", "22–40"][i], count)
}
