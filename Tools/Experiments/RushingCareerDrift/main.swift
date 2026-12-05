import Foundation

struct SkillShift: Decodable {
    let awareness: Double
}

struct HandoffTotals: Encodable {
    var runs = 0, yards = 0, stuffed = 0, explosives = 0, changedLane = 0, changedFirstDefender = 0

    mutating func record(_ play: PlayEvent, comparedWith actual: PlayEvent, at spot: Int) {
        let gain = min(100 - spot, max(-spot, play.yards))
        runs += 1
        yards += gain
        if gain <= 0 { stuffed += 1 }
        if gain >= 10 { explosives += 1 }
        if play.runRead?.lane != actual.runRead?.lane { changedLane += 1 }
        if play.runRead?.firstContact?.defenderID != actual.runRead?.firstContact?.defenderID { changedFirstDefender += 1 }
    }
}

enum HandoffMechanismAudit {
    enum Trial: String, CaseIterable {
        case lane, arrival, contact, all
        var changesLane: Bool { self == .lane || self == .all }
        var changesArrival: Bool { self == .arrival || self == .all }
        var changesContact: Bool { self == .contact || self == .all }
    }

    static var enabled = false
    static var followYear: Int?
    static var shift = 0.0
    static var totals: [String: HandoffTotals] = [:]

    static func awarenessToRestore(_ player: Athlete) -> Double {
        min(player.skills.awareness, max(0, shift))
    }

    static func record(_ actual: PlayEvent, replays: [(Trial, PlayEvent)], at spot: Int) {
        totals["actual", default: .init()].record(actual, comparedWith: actual, at: spot)
        for (trial, play) in replays {
            totals[trial.rawValue, default: .init()].record(play, comparedWith: actual, at: spot)
        }
    }
}

struct RecordedCareer: Encodable {
    let seed: UInt64
    let totals: [String: HandoffTotals]
}

let args = CommandLine.arguments
guard args.count >= 3 else { fatalError("Supply the measured shifts and career seeds") }
let growthBySeed = try JSONDecoder().decode([String: [String: SkillShift]].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for seed in args.dropFirst(2).compactMap(UInt64.init) {
    var career = Career(seed: seed)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    HandoffMechanismAudit.shift = growthBySeed[String(seed)]!["run defense LB"]!.awareness
    HandoffMechanismAudit.followYear = career.year + 5
    HandoffMechanismAudit.totals = [:]
    for season in 1...6 {
        for _ in 1...22 { try career.advanceWeek() }
        precondition(career.history.count == season)
        if season == 6 { break }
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
    precondition(HandoffMechanismAudit.totals.count == HandoffMechanismAudit.Trial.allCases.count + 1)
    let carries = HandoffMechanismAudit.totals["actual"]!.runs
    precondition(carries > 9_000 && HandoffMechanismAudit.totals.values.allSatisfy { $0.runs == carries })
    let result = RecordedCareer(seed: seed, totals: HandoffMechanismAudit.totals)
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}
