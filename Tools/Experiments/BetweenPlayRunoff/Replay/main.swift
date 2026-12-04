import Foundation
import XCTest

if ProcessInfo.processInfo.environment["CLOCK_REGRESSIONS"] == "1" {
    XCTMain([
        testCase([
            ("clock reflects time and score", ClockPlayCallingTests.testRunningClockReflectsTimeAndScore),
            ("clock continues through the end of a long gain", ClockPlayCallingTests.testClockKeepsRunningThroughTheEndOfAnExplosiveGain)
        ]),
        testCase([
            ("live fumbles retain spot, downs and credit", ContactFumbleTests.testLiveFumblesKeepPossessionSpotDownAndCreditsThroughTheBoxScore)
        ]),
        testCase([
            ("deep catches are helped less often", DeepCatchHelpTests.testHelpOnLiveCatchesFallsWithDepth)
        ])
    ])
}

let league = Career(seed: 64513)
var retainedScrambles: [UInt64] = []
var lostScrambles: [UInt64] = []
for seed in UInt64(1)...1800 {
    var match = try FootballGame(home: league.clubs[Int(seed) % 32], away: league.clubs[Int(seed + 1) % 32], seed: seed)
    let game = match.finish()
    for play in game.events where play.kind == .scramble {
        guard let fumble = play.contactFumble else { continue }
        if fumble.lost { lostScrambles.append(seed) }
        else { retainedScrambles.append(seed) }
    }
}
print("Retained scramble fumbles by seed: \(retainedScrambles)")
print("Lost scramble fumbles by seed: \(lostScrambles)")

var short = (tackled: 0, helped: 0)
var deep = (tackled: 0, helped: 0)
for career in UInt64(64511)...64522 {
    let clubs = Career(seed: career).clubs
    for fixture in 0..<136 {
        let home = fixture % 32, away = (home + 1 + fixture / 32 % 31) % 32
        var game = try FootballGame(home: clubs[home], away: clubs[away], seed: career &* 1000 &+ UInt64(fixture))
        game.observePass = { _, _, matchup, seed in
            var credit: TackleCredit?
            let played = Passing.resolve(matchup, seed: seed) { credit = $0 }
            guard played.result == .caught, let air = played.targetAirYards, air >= 0,
                  played.yards < matchup.yardsToGoal, let credit else { return }
            let helped = credit.assistID == nil ? 0 : 1
            if air < 10 { short.tackled += 1; short.helped += helped }
            else if air >= 20 { deep.tackled += 1; deep.helped += helped }
        }
        _ = game.finish()
    }
    if (career - 64511) % 4 == 3 {
        let shortRate = Double(short.helped) / Double(short.tackled)
        let deepRate = Double(deep.helped) / Double(deep.tackled)
        print("Through \(career): short \(short.helped)/\(short.tackled), deep \(deep.helped)/\(deep.tackled), deep/short \(deepRate / shortRate)")
    }
}
