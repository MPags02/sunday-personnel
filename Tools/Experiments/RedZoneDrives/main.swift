import Foundation

struct Possession: Codable {
    var club: Int
    var firstSpot: Int
    var reachedTwenty = false
    var snappedInsideTwenty = false
    var outcome = "end of period or possession"
    var touchdownKind: String?
}

private extension PlayEvent {
    var isOffensiveSnap: Bool {
        switch kind {
        case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel:
            return true
        case .kickoff, .punt, .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty:
            return false
        default:
            // An aborted snap is charted as a quarterback rush on the queued engine.
            precondition(kind.rawValue == "abortedSnap", "Unclassified play kind \(kind.rawValue)")
            return true
        }
    }

    var scoredOffensiveTouchdown: Bool { points >= 6 && scoringTeam == offenseID }
}

func possessions(_ game: GameRecord) -> [Possession] {
    var result = [Possession]()
    var drive: Possession?
    var previousQuarter = 1
    func end(_ outcome: String? = nil) {
        guard var finished = drive else { return }
        if let outcome { finished.outcome = outcome }
        result.append(finished)
        drive = nil
    }
    for play in game.events {
        if (previousQuarter == 2 && play.quarter >= 3) || (previousQuarter <= 4 && play.quarter > 4) { end() }
        previousQuarter = play.quarter
        if play.kind == .kickoff { end(); continue }
        if let d = drive, d.club != play.offenseID { end() }
        if drive == nil { drive = Possession(club: play.offenseID, firstSpot: play.spot) }
        if play.spot >= 80 {
            drive?.reachedTwenty = true
            if play.isOffensiveSnap { drive?.snappedInsideTwenty = true }
        }
        if play.kind == .fieldGoal { end("field goal") }
        else if play.kind == .missedKick { end("missed field goal") }
        else if play.kind == .punt { end("punt") }
        else if play.scoredOffensiveTouchdown {
            drive?.touchdownKind = play.kind.rawValue
            end("offensive touchdown")
        }
        else if play.turnoverLostBy == play.offenseID { end("turnover") }
        else if play.points > 0 { end("opponent score") }
        else if play.down == 4 && !play.firstDown && ![.offensivePenalty,.defensivePenalty].contains(play.kind) {
            end("fourth down stopped")
        }
    }
    end()
    return result
}


struct PassingInsideField: Encodable {
    var dropbacks = 0, throwsAtTarget = 0, contestedTargets = 0, openTargets = 0
    var pressured = 0, completions = 0, sacks = 0, turnovers = 0, throwaways = 0, scrambles = 0
    var scores = 0, endZoneTargets = 0, endZoneCompletions = 0, endZoneInterceptions = 0
    var yardsOnCatch = 0, airYardsOnCatch = 0

    mutating func add(_ play: PlayEvent, pass: PassEvidence) {
        dropbacks += 1
        if pass.chartedPressure { pressured += 1 }
        if pass.result == .thrownAway { throwaways += 1 }
        if pass.result == .sacked { sacks += 1 }
        if pass.result == .intercepted { turnovers += 1 }
        if pass.result == .scrambled { scrambles += 1 }
        if play.scoredOffensiveTouchdown { scores += 1 }
        if let air = pass.targetAirYards, play.targetID != nil {
            throwsAtTarget += 1
            let reachesEndZone = air >= 100 - play.spot
            if reachesEndZone {
                endZoneTargets += 1
                if pass.result == .intercepted { endZoneInterceptions += 1 }
            }
            if pass.targetOpen == true { openTargets += 1 }
            if pass.targetOpen == false { contestedTargets += 1 }
            if play.kind == .completion {
                completions += 1
                yardsOnCatch += play.yards
                airYardsOnCatch += min(air, 100 - play.spot)
                if reachesEndZone { endZoneCompletions += 1 }
            }
        }
    }
}


struct EndZoneWindow: Encodable {
    var targets = 0, completions = 0, open = 0, covered = 0, ungraded = 0
    var catchable = 0, defenderAtCatchPoint = 0, brokenUp = 0
    var interceptions = 0, pressured = 0

    mutating func add(_ play: PlayEvent, pass: PassEvidence) {
        targets += 1
        if play.kind == .completion { completions += 1 }
        if pass.targetOpen == true { open += 1 }
        else if pass.targetOpen == false { covered += 1 }
        else { ungraded += 1 }
        if pass.catchable == true { catchable += 1 }
        if pass.catchPointDefenderID != nil { defenderAtCatchPoint += 1 }
        if pass.breakupByID != nil { brokenUp += 1 }
        if pass.result == .intercepted { interceptions += 1 }
        if pass.chartedPressure { pressured += 1 }
    }
}

struct DesignedRunOutcomes: Encodable {
    var carries = 0, touchdowns = 0, fumbles = 0

    mutating func add(_ play: PlayEvent) {
        carries += 1
        if play.scoredOffensiveTouchdown && play.contactFumble == nil { touchdowns += 1 }
        if play.kind == .fumble || play.contactFumble != nil { fumbles += 1 }
    }

    static func band(at toGoal: Int) -> String {
        switch toGoal {
        case 1: return "1"
        case 2...5: return "2–5"
        case 6...10: return "6–10"
        case 11...20: return "11–20"
        default: preconditionFailure("Outside the red zone: \(toGoal)")
        }
    }
}

struct RedZoneOffensiveSnaps: Encodable {
    var snaps = 0, designedRuns = 0, rushingTouchdowns = 0

    mutating func add(_ play: PlayEvent, designedRun: Bool) {
        snaps += 1
        if designedRun {
            designedRuns += 1
            if play.scoredOffensiveTouchdown && play.contactFumble == nil { rushingTouchdowns += 1 }
        }
    }

    static func distanceBand(_ toGo: Int) -> String {
        switch toGo {
        case ...1: return "1"
        case 2...5: return "2–5"
        case 6...10: return "6–10"
        default: return "11+"
        }
    }
}

struct RedZonePlayCall {
    let key: String
    let defaultPass, shortPass, personnelPass: Bool
}

struct RedZoneCallPath: Encodable {
    var snaps = 0, defaultPasses = 0, shortPasses = 0, personnelPasses = 0
    var audibleRuns = 0, actualDropbacks = 0

    mutating func add(_ trace: RedZonePlayCall, play: PlayEvent, dropback: Bool) {
        snaps += 1
        if trace.defaultPass { defaultPasses += 1 }
        if trace.shortPass { shortPasses += 1 }
        if trace.personnelPass { personnelPasses += 1 }
        if play.runCheck != nil { audibleRuns += 1 }
        if dropback { actualDropbacks += 1 }
    }
}

struct SeasonRedZone: Encodable {
    var games = 0, points = 0, possessions = 0, offensiveTouchdowns = 0
    var reachedRedZone = 0, snappedInRedZone = 0, redZoneTouchdowns = 0
    var touchdownsAfterRedZoneSnap = 0
    var outcomes = [String: Int](), touchdownPlays = [String: Int]()
    var pass = [String: PassingInsideField]()
    var endZoneWindow = [String: EndZoneWindow]()
    var designedRunsByDown = [String: [Int: DesignedRunOutcomes]]()
    var opportunities = [String: [Int: [String: RedZoneOffensiveSnaps]]]()
    var shortFieldCalls = [String: RedZoneCallPath]()
}

enum RedZoneReplay {
    static var report = SeasonRedZone()
    private static var calls = [Int: RedZonePlayCall]()

    static func beginFixture() { calls.removeAll(keepingCapacity: true) }

    static func traceCall(_ play: PlayEvent, defaultRate: Double, shortRate: Double, packageRate: Double,
                          shortSetup: Bool, draw: Double, empty: Bool, emptyShare: Double, margin: Int) {
        func pass(_ rate: Double) -> Bool { empty || draw < chance(rate) }
        func withoutForcedEmpty(_ rate: Double) -> Double { (rate - emptyShare) / (1 - emptyShare) }
        let referenceClock = play.quarter <= 3 && !(play.quarter == 2 && play.seconds <= 120) && abs(margin) <= 8
        let clock = referenceClock ? "ordinary clock" : "other score or clock"
        let front = shortSetup ? "short setup" : "usual setup"
        let key = "\(play.down) · \(100 - play.spot) · \(play.toGo) · \(play.offensivePersonnel ?? "unknown") · \(front) · \(clock)"
        calls[play.id] = RedZonePlayCall(key: key, defaultPass: pass(withoutForcedEmpty(defaultRate)),
                                       shortPass: pass(withoutForcedEmpty(shortRate)), personnelPass: pass(packageRate))
    }

    static func record(_ game: GameRecord) {
        report.games += 1
        report.points += game.homePoints + game.awayPoints
        for drive in possessions(game) {
            report.possessions += 1
            let score = drive.outcome == "offensive touchdown"
            if score { report.offensiveTouchdowns += 1 }
            if drive.snappedInsideTwenty { report.snappedInRedZone += 1 }
            guard drive.reachedTwenty else { continue }
            report.reachedRedZone += 1
            report.outcomes[drive.outcome, default: 0] += 1
            if score {
                report.redZoneTouchdowns += 1
                if drive.snappedInsideTwenty { report.touchdownsAfterRedZoneSnap += 1 }
                if let kind = drive.touchdownKind { report.touchdownPlays[kind, default: 0] += 1 }
            }
        }
        for play in game.events {
            let toGoal = 100 - play.spot
            if (1...20).contains(toGoal) {
                let designedRun = play.rushingType.map { $0 != .scramble && $0 != .kneel } ?? false
                let band = DesignedRunOutcomes.band(at: toGoal)
                if designedRun {
                    report.designedRunsByDown[band, default: [:]][play.down, default: .init()].add(play)
                }
                let dropback = play.pass != nil && play.spike != true
                if (designedRun || dropback), (1...4).contains(play.down), play.toGo > 0 {
                    let distance = RedZoneOffensiveSnaps.distanceBand(play.toGo)
                    report.opportunities[band, default: [:]][play.down, default: [:]][distance, default: .init()]
                        .add(play, designedRun: designedRun)
                    if let trace = calls[play.id] {
                        report.shortFieldCalls[trace.key, default: .init()].add(trace, play: play, dropback: dropback)
                    }
                }
            }
            guard play.spot >= 65, let pass = play.pass else { continue }
            let band: String
            switch toGoal {
            case ...5: band = "1–5"
            case 6...10: band = "6–10"
            case 11...20: band = "11–20"
            default: band = "21–35"
            }
            report.pass[band, default: .init()].add(play, pass: pass)
            if let air = pass.targetAirYards, play.targetID != nil, air >= toGoal {
                let depth = air - toGoal < 5 ? "front five" : "back five"
                let flight = air < 6 ? "under six air yards" : "six or more air yards"
                report.endZoneWindow["\(band) · \(depth) · \(flight)", default: .init()].add(play, pass: pass)
            }
        }
    }
}

struct RedZoneRecord: Encodable {
    let seed: UInt64
    let season: Int
    let report: SeasonRedZone
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for season in 1...4 {
        RedZoneReplay.report = SeasonRedZone()
        for _ in 1...22 { try career.advanceWeek() }
        precondition(career.history.count == season && RedZoneReplay.report.games == 272)
        let result = RedZoneRecord(seed: seed, season: season, report: RedZoneReplay.report)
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
