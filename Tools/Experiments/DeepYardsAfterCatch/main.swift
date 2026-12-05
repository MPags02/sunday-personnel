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

struct MatchedContactTotals: Encodable {
    var plays = 0
    var oldYards = 0
    var locatedMarkerYards = 0
    var oldTen = 0
    var locatedTen = 0
    var oldZero = 0
    var locatedZero = 0
    var roomAtLeastTen = 0
    var noDefenderInTen = 0
    var markerCouldReachByOldFinish = 0
    var safetyCouldReachByOldFinish = 0
    var otherCouldReachByOldFinish = 0
    var markerTrackedBehind = 0

    mutating func record(old: RouteCatchRun.Result, located: RouteCatchRun.Result, room: Int,
                         reachByOldFinish: (marker: Bool, safety: Bool, other: Bool),
                         noDefenderInTen: Bool, markerTrackedBehind: Bool) {
        plays += 1
        oldYards += old.yards
        locatedMarkerYards += located.yards
        if old.yards >= 10 { oldTen += 1 }
        if located.yards >= 10 { locatedTen += 1 }
        if old.yards <= 0 { oldZero += 1 }
        if located.yards <= 0 { locatedZero += 1 }
        if room >= 10 {
            roomAtLeastTen += 1
            if noDefenderInTen { self.noDefenderInTen += 1 }
        }
        if reachByOldFinish.marker { markerCouldReachByOldFinish += 1 }
        if reachByOldFinish.safety { safetyCouldReachByOldFinish += 1 }
        if reachByOldFinish.other { otherCouldReachByOldFinish += 1 }
        if markerTrackedBehind { self.markerTrackedBehind += 1 }
    }
}

struct DeepYardsReport: Encodable {
    var games = 0
    var catches: [String: CatchTotals] = [:]
    var routeRuns: [String: RouteRunTotals] = [:]
    var matchedContact: [String: MatchedContactTotals] = [:]
}

enum DeepYardsAfterCatchReplay {
    private(set) static var enabled = false
    private static var playID: Int?
    private static var accepted: [Int: [(inout DeepYardsReport) -> Void]] = [:]
    static var report = DeepYardsReport()

    static func beginScheduledGame() {
        enabled = true
        playID = nil
        accepted.removeAll(keepingCapacity: true)
    }

    static func beginPass(_ id: Int) {
        if enabled { playID = id }
    }

    static func endPass() { playID = nil }

    private static func recordIfAccepted(_ record: @escaping (inout DeepYardsReport) -> Void) {
        guard let playID else { return }
        accepted[playID, default: []].append(record)
    }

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
        precondition(enabled)
        enabled = false
        report.games += 1
        for play in game.events {
            guard play.kind == .completion, let pass = play.pass, let air = pass.targetAirYards else { continue }
            if let observations = accepted.removeValue(forKey: play.id) {
                for observation in observations { observation(&report) }
            }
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
        let id = first.id
        recordIfAccepted { report in
            for label in [band, "\(band) | \(pursuit)"] {
                report.routeRuns[label, default: .init()].record(run: run, first: id, room: room,
                                                                safetyCouldReach: reached, runnerPastSlowerMarker: away)
            }
        }
    }
    /// Compares two receiving runs on the same catch and draw. Reach measures a straight upfield
    /// path from the catch landmark, using existing defenders' positions and the receiver's pace.
    static func compareContact(original: RouteCatchRun.Result, withMarker located: RouteCatchRun.Result,
                               receiver: Athlete, marker: FieldCatchPoint.Arrival, contact: RouteCatchRun.Contact,
                               air: Int, goal: Int, geometry: ThrowGeometry, flight: Double, sign: Double,
                               safety: ReceptionPursuer?, others: [ReceptionPursuer]) {
        let width = geometry.lateralDistance * sign
        let speed = max(OpenFieldChase.topSpeed(receiver) * 0.50, contact.upfieldPace)
        let corner = ReceptionPursuer(defender: marker.defender, width: width + marker.position.lateral * sign,
                                      depth: Double(air) + marker.position.forward,
                                      depthSpeed: OpenFieldChase.topSpeed(marker.defender), since: flight)
        func canReach(_ pursuer: ReceptionPursuer, atYards yards: Int) -> Bool {
            let at = flight + Double(yards) / speed
            return pursuer.distanceAtArrival(width: width, depth: Double(air + yards), flight: at) <= 1
        }
        let room = goal - air
        let available = [corner] + [safety].compactMap { $0 } + others
        let gapThroughTen = room >= 10 && !(0...10).contains { yards in available.contains { canReach($0, atYards: yards) } }
        let atFinish = max(0, original.yards - (original.missedGap ?? 0))
        let reach = (
            marker: canReach(corner, atYards: atFinish),
            safety: safety.map { canReach($0, atYards: atFinish) } ?? false,
            other: others.contains { canReach($0, atYards: atFinish) }
        )
        let band = depthBand(air)
        let leverage = contact.leverage.rawValue
        let markerTrackedBehind = contact.passedMarker
        recordIfAccepted { report in
            for key in [band, "\(band) | \(leverage)"] {
                report.matchedContact[key, default: .init()].record(old: original, located: located, room: room,
                    reachByOldFinish: reach, noDefenderInTen: gapThroughTen, markerTrackedBehind: markerTrackedBehind)
            }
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
        while !career.seasonEnded { try career.advanceWeek() }
        let report = DeepYardsAfterCatchReplay.report
        precondition(career.history.count == season && report.games == 272)
        for band in ["10-14", "15-19", "20-29", "30+"] {
            let credited = report.catches[band]?.catches ?? 0
            let routes = report.routeRuns[band]?.catches ?? 0
            let matched = report.matchedContact[band]?.plays ?? 0
            precondition(matched <= routes && routes <= credited, "Each run must match a credited gamebook completion")
        }
        let result = RecordedSeason(seed: seed, season: season, report: report)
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
