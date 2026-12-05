import Foundation

enum DraftDecisionProfile {
    struct Cost: Encodable {
        var calls = 0
        var seconds = 0.0
    }

    static var costs: [String: Cost] = [:]
    static var active = false

    static func start() -> Double? { active ? ProcessInfo.processInfo.systemUptime : nil }

    static func finish(_ key: String, _ start: Double?) {
        guard let start else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        costs[key, default: Cost()].calls += 1
        costs[key, default: Cost()].seconds += elapsed
    }

    static func measure<Value>(_ key: String, _ action: () throws -> Value) rethrows -> Value {
        let started = start()
        defer { finish(key, started) }
        return try action()
    }

    struct Sample: Encodable {
        let profileSeason: Int
        let gmPicks: Int
        let freeAgents: Int
        let inclusiveCosts: [String: Cost]
    }

    static func write(season: Int, picks: Int, agents: Int) throws {
        let sample = Sample(profileSeason: season, gmPicks: picks, freeAgents: agents, inclusiveCosts: costs)
        FileHandle.standardOutput.write(try JSONEncoder().encode(sample))
        FileHandle.standardOutput.write(Data([10]))
        costs = [:]
    }
}
