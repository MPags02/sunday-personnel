import Foundation

struct CatchPointTrial: Encodable {
    var passes = 0, targets = 0, baselineCatches = 0, trialCatches = 0
    var baselineArrivals = 0, trialArrivals = 0, baselinePicks = 0, trialPicks = 0
    var baselineBreakups = 0, trialBreakups = 0
    var wideouts = 0, tightEnds = 0, backs = 0, outlets = 0

    mutating func record(_ control: PassEvidence, trial: PassEvidence, matchup: PassMatchup, isGoalLineTarget: Bool) {
        passes += 1
        guard isGoalLineTarget else { return }
        targets += 1
        if control.result == .caught { baselineCatches += 1 }
        if trial.result == .caught { trialCatches += 1 }
        if control.catchPointDefenderID != nil { baselineArrivals += 1 }
        if trial.catchPointDefenderID != nil { trialArrivals += 1 }
        if control.result == .intercepted { baselinePicks += 1 }
        if trial.result == .intercepted { trialPicks += 1 }
        if control.breakupByID != nil { baselineBreakups += 1 }
        if trial.breakupByID != nil { trialBreakups += 1 }
        let player: Athlete
        if control.target == .outlet {
            outlets += 1
            player = matchup.outlet
        } else if control.secondRead?.targeted == true, let second = matchup.secondRoute {
            player = second.receiver
        } else { player = matchup.receiver }
        if player.position == .wr { wideouts += 1 }
        if player.position == .te { tightEnds += 1 }
        if player.position == .rb { backs += 1 }
    }
}

enum GoalLineCatchTrials {
    static var report: [String: CatchPointTrial] = [:]

    static func observe(_ matchup: PassMatchup, seed: UInt64) {
        let yards = matchup.yardsToGoal
        guard (1...35).contains(yards) else { return }
        let control = Passing.resolve(matchup, seed: seed)
        let arrivalOnly = Passing.resolve(matchup, seed: seed, chartShortEndZoneContests: true, onTackle: { _ in })
        let withChallenge = Passing.resolve(matchup, seed: seed, chartShortEndZoneContests: true,
                                            challengeFrontMarker: true, onTackle: { _ in })
        let goalLineTarget = control.target != nil && (control.targetAirYards ?? 0) >= yards
        if yards > 10 || !goalLineTarget {
            precondition(control == arrivalOnly && control == withChallenge, "Contest change escaped the goal line")
        } else {
            for trial in [arrivalOnly, withChallenge] {
                precondition(control.target == trial.target && control.targetAirYards == trial.targetAirYards
                             && control.pressureTime == trial.pressureTime && control.routeTime == trial.routeTime,
                             "Contest change altered the sampled throw")
            }
        }
        let band: String
        switch yards {
        case 1...5: band = "1–5"
        case 6...10: band = "6–10"
        case 11...20: band = "11–20"
        default: band = "21–35"
        }
        for (name, trial) in [("arrival only", arrivalOnly), ("front marker challenge", withChallenge)] {
            report["\(band) · \(name)", default: .init()].record(control, trial: trial, matchup: matchup,
                                                                 isGoalLineTarget: goalLineTarget)
            if goalLineTarget, let air = control.targetAirYards {
                let depth = air - yards < 5 ? "front five" : "back five"
                let flight = air < 6 ? "under six air yards" : "six or more air yards"
                report["\(band) · \(depth) · \(flight) · \(name)", default: .init()]
                    .record(control, trial: trial, matchup: matchup, isGoalLineTarget: true)
            }
        }
    }
}

struct RedZoneRecord: Encodable {
    let seed: UInt64
    let season: Int
    let report: [String: CatchPointTrial]
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for season in 1...4 {
        GoalLineCatchTrials.report = [:]
        for _ in 1...22 { try career.advanceWeek() }
        precondition(career.history.count == season && !GoalLineCatchTrials.report.isEmpty)
        let result = RedZoneRecord(seed: seed, season: season, report: GoalLineCatchTrials.report)
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
        if season == 4 { break }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let player = career.draft?.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: user).high < $1.report(observer: user).high
            }) else { fatalError("The user has a draft pick with no eligible player") }
            try career.chooseProspect(player.id)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
    }
}
