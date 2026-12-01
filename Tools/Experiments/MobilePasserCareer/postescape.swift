import Foundation
@testable import PersonnelCore

struct FinishCounts: Encodable {
    var games = 0, dropbacks = 0, pressures = 0, sacks = 0, sackYards = 0
    var scrambles = 0, slides = 0, beforeYards = 0, afterYards = 0, oldConversions = 0, newConversions = 0
    var oldScores = 0, newScores = 0, actualScrambleTackles = 0, exits = 0
    var lossesByDown: [Int: Int] = [:], slidesByDown: [Int: Int] = [:], slideGain: [Int: Int] = [:]
}

var report: [Int: FinishCounts] = [:]
for seed in [616121, 84217] {
    let league = Career(seed: UInt64(seed))
    var n = FinishCounts()
    for fixture in league.schedule {
        var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away], seed: UInt64(seed * 1000 + fixture.id))
        var calls: [Int: (PassMatchup, UInt64)] = [:]
        match.observePass = { _, id, look, draw in calls[id] = (look, draw) }
        let book = match.finish()
        n.games += 1
        for event in book.events {
            guard let play = event.pass, let (actual, draw) = calls[event.id] else { continue }
            var look = actual
            precondition(look.scrambleSituation != nil)
            look.scrambleSituation = nil
            let prior = Passing.resolve(look, seed: draw)
            // Finish the exact same dropback without its slide decision.
            precondition(play.result == prior.result && play.pressured == prior.pressured && play.pressureTime == prior.pressureTime)
            precondition(play.target == prior.target && play.actionTime == prior.actionTime)
            n.dropbacks += 1
            if play.pressured { n.pressures += 1 }
            if play.result == .sacked { n.sacks += 1; n.sackYards -= event.yards }
            guard play.result == .scrambled else { precondition(play.yards == prior.yards); continue }
            n.scrambles += 1
            n.beforeYards += prior.yards; n.afterYards += event.yards
            if prior.yards >= event.toGo { n.oldConversions += 1 }
            if event.yards >= event.toGo { n.newConversions += 1 }
            if prior.yards >= 100 - event.spot { n.oldScores += 1 }
            if event.yards >= 100 - event.spot { n.newScores += 1 }
            if event.tackle != nil { n.actualScrambleTackles += 1 }
            if event.ranOutOfBounds == true { n.exits += 1 }
            guard play.scrambleSlide == true else { precondition(prior.yards == event.yards); continue }
            precondition(event.ranOutOfBounds != true && event.tackle == nil && event.points == 0)
            n.slides += 1
            n.slidesByDown[event.down, default: 0] += 1; n.slideGain[event.yards, default: 0] += 1
            if prior.yards >= event.toGo && event.yards < event.toGo { n.lossesByDown[event.down, default: 0] += 1 }
        }
    }
    report[seed] = n
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
