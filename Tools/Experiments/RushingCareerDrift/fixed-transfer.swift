import Foundation

enum TransferWrapRule: String, CaseIterable {
    case released, fullRelief, halfRelief

    fileprivate var reliefDivisor: Double? {
        switch self {
        case .released: nil
        case .fullRelief: 2
        case .halfRelief: 4
        }
    }
}

extension LinebackerRunFit {
    func transferStudyFirstWrap(for runner: Athlete, space: Double, zone: Bool, tired: Double,
                                rule: TransferWrapRule) -> Double {
        guard let divisor = rule.reliefDivisor else {
            return escapeChance(space: space, zone: zone, tired: tired)
        }
        let relief = runner.position == .rb ? max(0, (70 - runner.skills.power) / divisor) : 0
        return chance(0.144 + space * 0.108 + (powerAdvantage + relief) * Self.contactSensitivity(zone: zone) - tired * 0.06)
    }
}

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

        mutating func add(_ event: PlayEvent, at spot: Int) {
            let gain = min(100 - spot, max(-spot, event.yards))
            yards += gain
            if gain >= 20 { longGains += 1 }
            if let contact = event.firstRunContact {
                firstContacts += 1
                if contact.escaped { firstEscapes += 1 }
            }
        }
    }

    struct Snapshot: Encodable {
        let move: Move
        var carries = 0
        var incoming: [String: Outcome] = [:]
        var outgoing: [String: Outcome] = [:]
    }

    private struct Carrier: Hashable { let team, player: Int }

    private struct ReplayedHandoff {
        let rule: TransferWrapRule
        let incoming, outgoing: PlayEvent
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
    private static var pending: [Int: [ReplayedHandoff]] = [:]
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

    static func stage(rule: TransferWrapRule, incoming: PlayEvent, outgoing: PlayEvent, at spot: Int) {
        pending[incoming.id, default: []].append(ReplayedHandoff(rule: rule, incoming: incoming, outgoing: outgoing, spot: spot))
    }

    static func confirm(_ official: PlayEvent) {
        guard let replays = pending.removeValue(forKey: official.id) else { return }
        let club = official.offenseID
        precondition(cases[club]?.move.incoming == official.carrierID)
        precondition(replays.count == TransferWrapRule.allCases.count)
        cases[club]!.carries += 1
        for play in replays {
            let key = play.rule.rawValue
            cases[club]!.incoming[key, default: Outcome()].add(play.incoming, at: play.spot)
            cases[club]!.outgoing[key, default: Outcome()].add(play.outgoing, at: play.spot)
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
                precondition(entry.incoming.count == TransferWrapRule.allCases.count && entry.outgoing.count == entry.incoming.count)
            }
            try output.write(contentsOf: encoder.encode(entry))
            try output.write(contentsOf: Data([10]))
        }
    }
}
