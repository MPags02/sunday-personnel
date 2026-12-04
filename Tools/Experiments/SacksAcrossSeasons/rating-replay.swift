import Foundation
@testable import PersonnelCore

struct Ratings: Codable {
    let power, speed, technique, awareness: Double

    static func - (lhs: Self, rhs: Self) -> Self {
        Self(power: lhs.power - rhs.power, speed: lhs.speed - rhs.speed,
             technique: lhs.technique - rhs.technique, awareness: lhs.awareness - rhs.awareness)
    }

    func apply(to skills: inout Skills) {
        skills.power = min(99, max(0, skills.power + power))
        skills.speed = min(99, max(0, skills.speed + speed))
        skills.technique = min(99, max(0, skills.technique + technique))
        skills.awareness = min(99, max(0, skills.awareness + awareness))
    }
}

struct Baseline: Decodable {
    struct Season: Decodable {
        struct Role: Decodable {
            let exposureWeightedMean: Ratings
        }
        let roles: [String: Role]
    }
    let seasons: [String: Season]

    func change(for arm: Arm) -> Ratings? {
        guard let first = seasons["1"]?.roles[arm.rawValue]?.exposureWeightedMean,
              let fourth = seasons["4"]?.roles[arm.rawValue]?.exposureWeightedMean else { return nil }
        return fourth - first
    }
}

enum Arm: String, CaseIterable, Encodable {
    case opening, passers, blockers, rushers, combined

    static func group(for position: Position) -> Self? {
        switch position {
        case .qb: return .passers
        case .ot, .og, .c: return .blockers
        case .edge, .dt, .lb: return .rushers
        default: return nil
        }
    }

    func roster(_ club: GameClub, shifts: [Arm: Ratings]) -> GameClub {
        guard self != .opening else { return club }
        var changed = club
        for index in changed.players.indices {
            guard let group = Self.group(for: changed.players[index].position),
                  self == .combined || self == group, let ratings = shifts[group] else { continue }
            ratings.apply(to: &changed.players[index].skills)
        }
        return changed
    }
}

struct Dropbacks: Encodable {
    var attempts = 0, sacks = 0, scrambles = 0
    var chartedDropbacks = 0, pressuredDropbacks = 0, pressuredSacks = 0
    var timedThrows = 0, throwSeconds = 0.0

    mutating func record(_ game: GameRecord) {
        var passAttempts = 0, sacksTaken = 0
        for play in game.events where play.passerID != nil {
            let thrown: Bool
            switch play.kind {
            case .completion, .incompletion, .interception:
                passAttempts += 1
                thrown = true
            case .sack:
                sacksTaken += 1
                thrown = false
            case .scramble:
                scrambles += 1
                thrown = false
            default: continue
            }
            guard let pass = play.pass else { continue }
            chartedDropbacks += 1
            if pass.pressured {
                pressuredDropbacks += 1
                if play.kind == .sack { pressuredSacks += 1 }
            }
            if thrown && play.spike != true {
                timedThrows += 1
                throwSeconds += pass.decisionTime
            }
        }
        precondition(passAttempts == game.players.values.reduce(0) { $0 + $1.attempts }, "Passing attempts must match the box.")
        precondition(sacksTaken == game.players.values.reduce(0) { $0 + $1.sacksTaken }, "Sacks must match the box.")
        attempts += passAttempts
        sacks += sacksTaken
    }
}

struct Replay: Encodable {
    let seed: UInt64
    let games: Int
    let arm: Arm
    let results: Dropbacks
}

@main
enum RatingReplay {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count >= 3, args.dropFirst(2).allSatisfy({ UInt64($0) != nil }) else {
            fputs("Usage: rating-replay BASELINE.json SEED [SEED ...] > ratings.jsonl\n", stderr)
            exit(2)
        }
        let baseline = try JSONDecoder().decode(Baseline.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
        let groups: [Arm] = [.passers, .blockers, .rushers]
        let shifts = Dictionary(uniqueKeysWithValues: groups.compactMap { arm in
            baseline.change(for: arm).map { (arm, $0) }
        })
        guard shifts.count == groups.count else {
            fputs("Expected all three position groups in seasons one and four.\n", stderr)
            exit(2)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let output = FileHandle.standardOutput
        for seed in args.dropFirst(2).compactMap(UInt64.init) {
            let career = Career(seed: seed)
            let fixtures = career.schedule.filter { (1...18).contains($0.week) }
            precondition(fixtures.count == 272)
            for arm in Arm.allCases {
                let clubs = career.clubs.map { arm.roster($0, shifts: shifts) }
                var counts = Dropbacks()
                for fixture in fixtures {
                    let gameSeed = seed &* 65_537 &+ UInt64(fixture.id) &* 1_009
                    var game = try FootballGame(home: clubs[fixture.home], away: clubs[fixture.away], seed: gameSeed)
                    let completed = game.finish()
                    precondition(completed.final)
                    counts.record(completed)
                }
                output.write(try encoder.encode(Replay(seed: seed, games: fixtures.count, arm: arm, results: counts)))
                output.write(Data([10]))
            }
        }
    }
}
