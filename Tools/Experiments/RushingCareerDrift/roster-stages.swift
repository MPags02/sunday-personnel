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
        let changes = RushingCareerAudit.changes(from: before, to: after)
        steps.append(OffseasonRosterStep(name: name, before: totals(before), after: totals(after),
                                        growth: changes.growth, arrivals: changes.arrivals, departures: changes.departed))
        previous = after
    }

    static func finish(seed: UInt64, season: Int) throws {
        guard let destination else { return }
        precondition(previous != nil && steps.count == 9)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let row = OffseasonRosterSeason(seed: seed, season: season, steps: steps)
        try destination.write(contentsOf: encoder.encode(row) + Data([10]))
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
