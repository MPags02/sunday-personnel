import Foundation
@testable import PersonnelCore

struct Opportunities: Encodable {
    var games = 0, drops = 0, clean = 0, pressured = 0, unpressuredRuns = 0, pressuredRuns = 0
    var screens = 0, lateDownMustThrow = 0, openFirst = 0, openSecond = 0, secondUnresolved = 0
    var openOutlet = 0, unchartedOutlet = 0, namedClosedOutlet = 0, heldIn = 0
    var remaining: [String: Int] = [:], actualDecision: [String: Int] = [:], shells: [String: Int] = [:]
    var actualActionTime: [String: Int] = [:], stillClearAt: [String: Int] = [:]
}

var seasons: [Int: Opportunities] = [:]
for seed in [616121,84217] {
    let league = Career(seed: UInt64(seed))
    var counts = Opportunities()
    for fixture in league.schedule {
        var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away], seed: UInt64(seed * 1000 + fixture.id))
        var calls: [Int: (PassMatchup, UInt64)] = [:]
        match.observePass = { _, id, matchup, ball in calls[id] = (matchup, ball) }
        let book = match.finish()
        counts.games += 1
        for event in book.events {
            guard let pass = event.pass, let (look, seed) = calls[event.id] else { continue }
            counts.drops += 1
            if pass.pressured {
                counts.pressured += 1
                if pass.result == .scrambled { counts.pressuredRuns += 1 }
                continue
            }
            counts.clean += 1
            if pass.result == .scrambled { counts.unpressuredRuns += 1 }
            if look.screen != nil { counts.screens += 1; continue }
            if look.finalPassingChance { counts.lateDownMustThrow += 1; continue }
            if pass.separated { counts.openFirst += 1; continue }
            guard let secondIsOpen = pass.secondRead?.open else { counts.secondUnresolved += 1; continue }
            if secondIsOpen { counts.openSecond += 1; continue }
            if look.holdsOutlet == true {
                counts.heldIn += 1
            } else if let duty = look.duties {
                if duty.outletRead(receiver: look.outlet, shell: look.shell, learning: look.coverageLearning, seed: seed).chart.open {
                    counts.openOutlet += 1; continue
                }
                counts.namedClosedOutlet += 1
            } else { counts.unchartedOutlet += 1; continue }
            let availableSeconds = pass.pressureTime - pass.actionTime
            counts.remaining["all", default: 0] += 1
            let timeBin = pass.actionTime < 2.5 ? "under 2.5" : pass.actionTime < 3.5 ? "2.5 to <3.5" : "3.5+"
            counts.actualActionTime[timeBin, default: 0] += 1
            for when in [2.5, 3.5, 4.0] where pass.actionTime <= when && when < pass.pressureTime {
                counts.stillClearAt["\(when) seconds", default: 0] += 1
            }
            for gap in [0.25,0.40,0.60] where availableSeconds >= gap {
                counts.remaining["at least \(gap) seconds", default: 0] += 1
            }
            counts.actualDecision[pass.result.rawValue, default: 0] += 1
            counts.shells[look.shell.rawValue, default: 0] += 1
        }
    }
    seasons[seed] = counts
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(seasons).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
