import Foundation

public enum RushingType: String, Codable, CaseIterable {
    case optionKeep = "Designed keeps", optionGive = "Option handoffs", handoff = "Other handoffs"
    case sneak = "QB sneaks", scramble = "Scrambles", kneel = "Kneels", abortedSnap = "Aborted snaps"
}

public struct RushProduction: Codable, Equatable {
    public var carries = 0, yards = 0, firstDowns = 0, touchdowns = 0, contacts = 0
    mutating func add(_ other: Self) {
        carries += other.carries
        yards += other.yards
        firstDowns += other.firstDowns
        touchdowns += other.touchdowns
        contacts += other.contacts
    }
}

public struct RushUsage: Codable, Equatable {
    public struct ContactYards: Codable, Equatable {
        public var carries = 0, before = 0, after = 0

        mutating func add(_ other: Self) {
            carries += other.carries
            before += other.before
            after += other.after
        }
    }

    public private(set) var contactYards: ContactYards?
    /// A subset of scrambles, recorded only when the progression and exit were charted.
    public private(set) var cleanPocketRuns: RushProduction?
    public private(set) var receiverSweeps: RushProduction?
    public var runs: [RushingType: RushProduction] = [:]
    public var reads = 0, gives = 0, right = 0, late = 0
    private enum CodingKeys: String, CodingKey { case runs, sneaks, reads, gives, right, late, contactYards, cleanPocketRuns, receiverSweeps }
    public init() {}

    // Older clients can still open a career that contains sneaks. Keep the new
    // production out of their dictionary of known rushing types on disk.
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        contactYards = try box.decodeIfPresent(ContactYards.self, forKey: .contactYards)
        cleanPocketRuns = try box.decodeIfPresent(RushProduction.self, forKey: .cleanPocketRuns)
        receiverSweeps = try box.decodeIfPresent(RushProduction.self, forKey: .receiverSweeps)
        runs = try box.decode([RushingType: RushProduction].self, forKey: .runs)
        if let sneaks = try box.decodeIfPresent(RushProduction.self, forKey: .sneaks) { runs[.sneak] = sneaks }
        reads = try box.decode(Int.self, forKey: .reads)
        gives = try box.decode(Int.self, forKey: .gives)
        right = try box.decode(Int.self, forKey: .right)
        late = try box.decode(Int.self, forKey: .late)
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encodeIfPresent(contactYards, forKey: .contactYards)
        try box.encodeIfPresent(cleanPocketRuns, forKey: .cleanPocketRuns)
        try box.encodeIfPresent(receiverSweeps, forKey: .receiverSweeps)
        var earlierTypes = runs
        try box.encodeIfPresent(earlierTypes.removeValue(forKey: .sneak), forKey: .sneaks)
        try box.encode(earlierTypes, forKey: .runs)
        try box.encode(reads, forKey: .reads)
        try box.encode(gives, forKey: .gives)
        try box.encode(right, forKey: .right)
        try box.encode(late, forKey: .late)
    }

    mutating func recordDecision(_ option: ReadOption) {
        reads += 1
        if !option.kept { gives += 1 }
        if option.correct { right += 1 }
        if option.late { late += 1 }
    }
    mutating func recordCarry(_ type: RushingType, play: PlayEvent) {
        if let before = play.runRead?.firstContact?.yardsFromLine ?? play.receiverMotion?.firstContact?.yardsFromLine {
            var split = contactYards ?? ContactYards()
            split.add(ContactYards(carries: 1, before: before, after: play.yards - before))
            contactYards = split
        }
        let score = play.points >= 6 && play.scoringTeam == play.offenseID
        // A touchdown scored with the carrier's loose ball belongs to whoever recovered it, as in his rushing line.
        let result = RushProduction(carries: 1, yards: play.yards, firstDowns: play.firstDown || score ? 1 : 0,
                                    touchdowns: score && play.contactFumble == nil ? 1 : 0, contacts: play.firstRunContact == nil ? 0 : 1)
        runs[type, default: RushProduction()].add(result)
        if play.receiverMotion?.handoff == true {
            var sweeps = receiverSweeps ?? RushProduction()
            sweeps.add(result)
            receiverSweeps = sweeps
        }
        if type == .scramble, play.pass?.ranFromCleanPocket == true {
            var work = cleanPocketRuns ?? RushProduction()
            work.add(result)
            cleanPocketRuns = work
        }
    }
    mutating func add(_ other: Self) {
        if let incoming = other.receiverSweeps {
            var sweeps = receiverSweeps ?? RushProduction()
            sweeps.add(incoming)
            receiverSweeps = sweeps
        }
        if let recorded = other.cleanPocketRuns {
            var work = cleanPocketRuns ?? RushProduction()
            work.add(recorded)
            cleanPocketRuns = work
        }
        if let incoming = other.contactYards {
            var split = contactYards ?? ContactYards()
            split.add(incoming)
            contactYards = split
        }
        reads += other.reads
        gives += other.gives
        right += other.right
        late += other.late
        for (type, result) in other.runs { runs[type, default: RushProduction()].add(result) }
    }
}

public extension PlayEvent {
    var rushingType: RushingType? {
        switch kind {
        case .kneel: return .kneel
        case .abortedSnap: return .abortedSnap
        case .scramble: return .scramble
        case .run, .fumble:
            if sneak != nil { return .sneak }
            if let readOption { return readOption.kept ? .optionKeep : .optionGive }
            return chartedHandoff == true ? .handoff : nil
        default: return nil
        }
    }
}

extension PlayerLine {
    var historicalQBRushLine: String? {
        guard rushes > 0 else { return nil }
        guard let runs = rushUsage?.runs, !runs.isEmpty else { return "Rushing · \(rushes) for \(rushYards) yd" }
        var parts: [String] = []
        var charted = 0, chartedYards = 0
        for type in RushingType.allCases {
            guard let result = runs[type] else { continue }
            let label = type == .optionKeep ? "Keeps" : type.rawValue
            parts.append("\(label) \(result.carries) for \(result.yards) yd")
            charted += result.carries
            chartedYards += result.yards
        }
        if charted < rushes { parts.append("Uncharted \(rushes - charted) for \(rushYards - chartedYards) yd") }
        return parts.joined(separator: " · ")
    }

    var rushUsageFacts: [String] {
        guard let usage = rushUsage else { return [] }
        var facts: [String] = []
        if let sweeps = usage.receiverSweeps, sweeps.carries > 0 {
            facts.append("Jet handoffs · \(sweeps.carries) · \(sweeps.firstDowns) first \(sweeps.firstDowns == 1 ? "down" : "downs")")
        }
        if let split = usage.contactYards, split.carries > 0 {
            let count = Double(split.carries)
            let before = String(format: "%.1f", Double(split.before) / count)
            let after = String(format: "%.1f", Double(split.after) / count)
            facts.append("Contact · \(before) yd before / \(after) after per carry (\(split.carries) charted)")
        }
        if usage.reads > 0 {
            facts.append("Read option · \(usage.reads - usage.gives) keeps / \(usage.gives) gives · \(usage.right)/\(usage.reads) correct · \(usage.late) late")
        }
        for type in RushingType.allCases {
            guard let result = usage.runs[type] else { continue }
            // An ordinary back's headline already shows his lone type of carry.
            if type == .handoff && usage.runs.count == 1 && result.carries == rushes { continue }
            var fact = "\(type.rawValue) · \(result.carries) for \(result.yards) yd"
            if type == .scramble, let clean = usage.cleanPocketRuns {
                fact += " · \(clean.carries) charted from clean pockets"
            }
            if result.touchdowns > 0 { fact += " · \(result.touchdowns) TD" }
            if type == .sneak || type == .optionKeep || type == .optionGive {
                let conversion = result.firstDowns == 1 ? "first down" : "first downs"
                let contact = result.contacts == 1 ? "charted contact" : "charted contacts"
                fact += " · \(result.firstDowns) \(conversion) · \(result.contacts) \(contact)"
            }
            facts.append(fact)
        }
        let unknown = rushes - usage.runs.values.reduce(0) { $0 + $1.carries }
        if unknown > 0 { facts.append("\(unknown) earlier carries with uncharted type") }
        return facts
    }
}
