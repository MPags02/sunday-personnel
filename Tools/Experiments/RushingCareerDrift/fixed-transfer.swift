import Foundation

enum TransferRunAudit {
    struct Move: Codable, Equatable {
        let seed: UInt64
        let age, destination, origin, incoming, outgoing, actualCarries: Int
        let priorGap: Double
    }

    struct Outcome: Encodable {
        var yards = 0
        var longGains = 0
        var firstContacts = 0
        var firstEscapes = 0
        var markedContacts = 0
        var beforeContact = 0
        var afterContact = 0
        var unmarkedYards = 0

        mutating func add(_ event: PlayEvent, at spot: Int) {
            let gain = min(100 - spot, max(-spot, event.yards))
            yards += gain
            if gain >= 20 { longGains += 1 }
            if let contact = event.firstRunContact {
                firstContacts += 1
                if contact.escaped { firstEscapes += 1 }
            }
            if let mark = event.firstRunContact?.yardsFromLine {
                markedContacts += 1
                beforeContact += mark
                afterContact += gain - mark
            } else {
                unmarkedYards += gain
            }
        }
    }

    // A set bit selects incoming power for that use. The remaining uses follow
    // the carrier profile passed to the resolver.
    struct FittedPower {
        static let combinations = 16
        let travel, firstEscape, pursuit: Double
        let carrier: Double

        init(mask: Int, incoming: Double, outgoing: Double) {
            func power(_ bit: Int) -> Double { mask & (1 << bit) == 0 ? outgoing : incoming }
            travel = power(0)
            firstEscape = power(1)
            pursuit = power(2)
            carrier = power(3)
        }

        static func profileName(context: String, mask: Int) -> String { "\(context)-stage-\(mask)" }
    }

    private static let profileCount = 4 + 2 * (FittedPower.combinations - 2)

    struct Snapshot: Encodable {
        let move: Move
        var carries = 0
        var profiles: [String: Outcome] = [:]
    }

    private struct Carrier: Hashable { let team, player: Int }

    private struct ReplayedHandoff {
        let profiles: [String: PlayEvent]
        let spot: Int
    }

    private static let chosen: [Move] = {
        guard let path = ProcessInfo.processInfo.environment["TRANSFER_MOVE_PLAN"] else {
            fatalError("Expected the pinned transfer move plan")
        }
        let data = try! Data(contentsOf: URL(fileURLWithPath: path))
        return try! JSONDecoder().decode([Move].self, from: data)
    }()

    private(set) static var enabled = false
    private static var pending: [Int: ReplayedHandoff] = [:]
    private static var seed: UInt64?
    private static var recent: [Carrier: Skills] = [:]
    private static var cases: [Int: Snapshot] = [:]
    private static var outgoingSkills: [Int: Skills] = [:]

    static func begin(seed: UInt64, age: Int) {
        let previous = self.seed == seed ? recent : [:]
        self.seed = seed
        recent.removeAll(keepingCapacity: true)
        cases.removeAll(keepingCapacity: true)
        outgoingSkills.removeAll(keepingCapacity: true)
        for move in chosen where move.seed == seed && move.age == age {
            precondition(cases[move.destination] == nil)
            guard let skills = previous[Carrier(team: move.destination, player: move.outgoing)] else {
                preconditionFailure("Missing preceding handoff profile in seed \(seed), year \(age), club \(move.destination)")
            }
            cases[move.destination] = Snapshot(move: move)
            outgoingSkills[move.destination] = skills
        }
    }

    static func beginGame(regularSeason: Bool) {
        enabled = regularSeason
        pending.removeAll(keepingCapacity: true)
    }

    static func endGame() { enabled = false }

    static func observeCarrier(_ runner: Athlete, club: Int) {
        recent[Carrier(team: club, player: runner.id)] = runner.skills
    }

    static func replacement(for club: Int, carrier: Int) -> Skills? {
        guard cases[club]?.move.incoming == carrier else { return nil }
        return outgoingSkills[club]
    }

    static func stage(id: Int, profiles: [String: PlayEvent], at spot: Int) {
        precondition(profiles.count == profileCount && pending[id] == nil)
        pending[id] = ReplayedHandoff(profiles: profiles, spot: spot)
    }

    static func confirm(_ official: PlayEvent) {
        guard let replay = pending.removeValue(forKey: official.id) else { return }
        let club = official.offenseID
        precondition(cases[club]?.move.incoming == official.carrierID)
        cases[club]!.carries += 1
        for (name, play) in replay.profiles {
            cases[club]!.profiles[name, default: Outcome()].add(play, at: replay.spot)
        }
    }

    static func emit(encoder: JSONEncoder) throws {
        guard !cases.isEmpty else { return }
        guard let path = ProcessInfo.processInfo.environment["TRANSFER_REPLAY_LEDGER"] else {
            fatalError("Expected a transfer replay ledger path")
        }
        let output = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? output.close() }
        try output.seekToEnd()
        for club in cases.keys.sorted() {
            let entry = cases[club]!
            precondition(entry.carries <= entry.move.actualCarries)
            if entry.carries > 0 {
                precondition(entry.profiles.count == profileCount)
            }
            try output.write(contentsOf: encoder.encode(entry))
            try output.write(contentsOf: Data([10]))
        }
    }
}
