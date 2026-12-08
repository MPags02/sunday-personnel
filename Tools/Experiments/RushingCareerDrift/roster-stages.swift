import Foundation

private struct OffseasonRosterStep: Encodable {
    let name: String
    let before, after, growth, arrivals, departures: [String: SkillTotals]
}

private struct OffseasonRosterSeason: Encodable {
    let seed: UInt64
    let season: Int
    let steps: [OffseasonRosterStep]
}

enum OffseasonRosterAudit {
    private static let destination: FileHandle? = ProcessInfo.processInfo.environment["ROSTER_STAGE_OUTPUT"].map {
        try! FileHandle(forWritingTo: URL(fileURLWithPath: $0))
    }
    private static let campDestination: FileHandle? = ProcessInfo.processInfo.environment["DRAFT_CAMP_OUTPUT"].map {
        try! FileHandle(forWritingTo: URL(fileURLWithPath: $0))
    }
    private static var campBoundaries: [[Int: Athlete]] = []
    private static var campSteps: [OffseasonRosterStep] = []
    private static var previous: [Int: Athlete]?
    private static var steps: [OffseasonRosterStep] = []

    static func begin(_ roster: [Int: Athlete]) {
        guard destination != nil else { return }
        precondition(previous == nil && steps.isEmpty)
        previous = roster
    }

    static func observe(_ name: String, _ career: Career) {
        guard let before = previous else { return }
        let after = rosterByID(career)
        steps.append(step(name, before: before, after: after))
        if name == "Draft and camp opening", campDestination != nil {
            precondition(campBoundaries.count == 3 && campSteps.isEmpty)
            let rosters = [before] + campBoundaries + [after]
            let names = ["Draft before training", "Training camp ratings", "Seller and trade desks", "Medical recovery and holdouts"]
            for (index, name) in names.enumerated() {
                campSteps.append(step(name, before: rosters[index], after: rosters[index + 1]))
            }
        }
        previous = after
    }

    static func captureCampBoundary(_ career: Career) {
        guard campDestination != nil, previous != nil else { return }
        precondition(steps.last?.name == "First market round" && campBoundaries.count < 3)
        campBoundaries.append(rosterByID(career))
    }

    private static func step(_ name: String, before: [Int: Athlete], after: [Int: Athlete]) -> OffseasonRosterStep {
        let movement = RushingCareerAudit.changes(from: before, to: after)
        return OffseasonRosterStep(name: name, before: totals(before), after: totals(after),
                                   growth: movement.growth, arrivals: movement.arrivals, departures: movement.departed)
    }

    static func finish(seed: UInt64, season: Int) throws {
        guard let destination else { return }
        precondition(previous != nil && steps.count == 9)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let row = OffseasonRosterSeason(seed: seed, season: season, steps: steps)
        try destination.write(contentsOf: encoder.encode(row) + Data([10]))
        if let campDestination {
            precondition(campSteps.count == 4)
            let detail = OffseasonRosterSeason(seed: seed, season: season, steps: campSteps)
            try campDestination.write(contentsOf: encoder.encode(detail) + Data([10]))
        }
        campBoundaries.removeAll(keepingCapacity: true)
        campSteps.removeAll(keepingCapacity: true)
        previous = nil
        steps.removeAll(keepingCapacity: true)
    }

    private static func totals(_ roster: [Int: Athlete]) -> [String: SkillTotals] {
        var result: [String: SkillTotals] = [:]
        for id in roster.keys.sorted() {
            let athlete = roster[id]!
            guard let role = RushingCareerAudit.group(athlete.position) else { continue }
            result[role, default: .init()].add(athlete.skills)
        }
        return result
    }
}
