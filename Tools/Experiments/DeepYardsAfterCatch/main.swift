import Foundation

struct CatchTotals: Encodable {
    var catches = 0
    var yardsAfterCatch = 0
    var noAdvance = 0
    var atLeastFive = 0
    var atLeastTen = 0
    var atLeastTwenty = 0
    var scoring = 0
    var scoredOnAirYards = 0
    var tackled = 0
    var assist = 0

    mutating func record(yards: Int, scoring: Bool, endZone: Bool, tackle: TackleCredit?) {
        catches += 1
        yardsAfterCatch += yards
        if yards <= 0 { noAdvance += 1 }
        if yards >= 5 { atLeastFive += 1 }
        if yards >= 10 { atLeastTen += 1 }
        if yards >= 20 { atLeastTwenty += 1 }
        if scoring { self.scoring += 1 }
        if endZone { scoredOnAirYards += 1 }
        if tackle != nil { tackled += 1 }
        if tackle?.assistID != nil { assist += 1 }
    }
}

struct RouteRunTotals: Encodable {
    var catches = 0
    var yardsAfterCatch = 0
    var firstHeld = 0
    var firstHeldWithinOne = 0
    var beatFirst = 0
    var supportStopped = 0
    var otherFinishes = 0
    var safetyWithinOneAtStop = 0
    var stalledBehindWithRoom = 0

    mutating func record(run: RouteCatchRun.Result, first: Int, room: Int, safetyCouldReach: Bool,
                         runnerPastSlowerMarker: Bool) {
        catches += 1
        yardsAfterCatch += run.yards
        if run.tackler == first, run.pursuit == nil {
            firstHeld += 1
            if run.yards <= 1 { firstHeldWithinOne += 1 }
            if !safetyCouldReach && runnerPastSlowerMarker && room >= 10 { stalledBehindWithRoom += 1 }
        } else if run.pursuit?.supportTacklerID != nil {
            supportStopped += 1
        } else {
            otherFinishes += 1
        }
        if run.pursuit?.beatenDefenderID != nil { beatFirst += 1 }
        if safetyCouldReach { safetyWithinOneAtStop += 1 }
    }
}

struct DeepYardsReport: Encodable {
    var games = 0
    var catches: [String: CatchTotals] = [:]
    var routeRuns: [String: RouteRunTotals] = [:]
}

enum DeepYardsAfterCatchReplay {
    static var enabled = false
    static var report = DeepYardsReport()

    static func depthBand(_ air: Int) -> String {
        switch air {
        case ..<0: return "behind line"
        case 0...4: return "0-4"
        case 5...9: return "5-9"
        case 10...14: return "10-14"
        case 15...19: return "15-19"
        case 20...29: return "20-29"
        default: return "30+"
        }
    }

    static func recordGame(_ game: GameRecord) {
        report.games += 1
        for play in game.events {
            guard play.kind == .completion, let pass = play.pass, let air = pass.targetAirYards else { continue }
            let toGoal = 100 - play.spot
            let endZone = air >= toGoal
            let yards = endZone ? 0 : pass.yards - air
            let scored = play.points >= 6
            let band = depthBand(air)
            report.catches[band, default: .init()].record(yards: yards, scoring: scored, endZone: endZone, tackle: play.tackle)
            if toGoal - air >= 10 {
                report.catches["\(band) | room 10+", default: .init()]
                    .record(yards: yards, scoring: scored, endZone: endZone, tackle: play.tackle)
            }
        }
    }

    static func recordRun(_ run: RouteCatchRun.Result, air: Int, toGoal: Int, receiver: Athlete, first: Athlete,
                          approach: RouteCatchRun.Contact?, safety: ReceptionPursuer?, travel: Double, open: Bool) {
        let room = toGoal - air
        let band = depthBand(air)
        let pursuit = approach?.leverage.rawValue ?? (open ? "open, no assigned marker at catch" : "other cover, no assigned marker at catch")
        let runSeconds = OpenFieldChase.runTime(receiver: receiver, firstContact: run.yards - (run.missedGap ?? 0),
                                               yardsAfterCatch: run.yards)
        let reached = safety.map { $0.distanceAtArrival(width: 0, depth: Double(air + run.yards), flight: travel + runSeconds) <= 1 } ?? false
        let away = approach?.passedMarker == true && receiver.skills.speed >= first.skills.speed
        for label in [band, "\(band) | \(pursuit)"] {
            report.routeRuns[label, default: .init()].record(run: run, first: first.id, room: room,
                                                            safetyCouldReach: reached, runnerPastSlowerMarker: away)
        }
    }
}

struct RecordedSeason: Encodable {
    let seed: UInt64
    let season: Int
    let report: DeepYardsReport
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
let careerID = UUID(uuidString: "00000000-0000-4000-8000-000000000385")!
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    var career = Career(seed: seed, id: careerID)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for season in 1...4 {
        DeepYardsAfterCatchReplay.report = DeepYardsReport()
        while !career.seasonEnded {
            DeepYardsAfterCatchReplay.enabled = career.week <= 18
            try career.advanceWeek()
        }
        DeepYardsAfterCatchReplay.enabled = false
        precondition(career.history.count == season && DeepYardsAfterCatchReplay.report.games == 272)
        let result = RecordedSeason(seed: seed, season: season, report: DeepYardsAfterCatchReplay.report)
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
        if season == 4 { break }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let player = career.draft?.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: user).high < $1.report(observer: user).high
            }) else { fatalError("No available player for the user's draft pick") }
            try career.chooseProspect(player.id)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
    }
}
