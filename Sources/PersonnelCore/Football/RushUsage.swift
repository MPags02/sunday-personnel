import Foundation

public enum RushingType: String, Codable, CaseIterable {
    case optionKeep = "Designed keeps", optionGive = "Option handoffs", handoff = "Other handoffs"
    case scramble = "Scrambles", kneel = "Kneels"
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
    public var runs: [RushingType: RushProduction] = [:]
    public var reads = 0, gives = 0, right = 0, late = 0
    mutating func recordDecision(_ option: ReadOption) {
        reads += 1
        if !option.kept { gives += 1 }
        if option.correct { right += 1 }
        if option.late { late += 1 }
    }
    mutating func recordCarry(_ type: RushingType, play: PlayEvent) {
        let score = play.points >= 6 && play.scoringTeam == play.offenseID
        let result = RushProduction(carries: 1, yards: play.yards, firstDowns: play.firstDown || score ? 1 : 0,
                                    touchdowns: score ? 1 : 0, contacts: play.firstRunContact == nil ? 0 : 1)
        runs[type, default: RushProduction()].add(result)
    }
    mutating func add(_ other: Self) {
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
        case .scramble: return .scramble
        case .run, .fumble:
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
        if usage.reads > 0 {
            facts.append("Read option · \(usage.reads - usage.gives) keeps / \(usage.gives) gives · \(usage.right)/\(usage.reads) correct · \(usage.late) late")
        }
        for type in RushingType.allCases {
            guard let result = usage.runs[type] else { continue }
            // An ordinary back's headline already shows his lone type of carry.
            if type == .handoff && usage.runs.count == 1 && result.carries == rushes { continue }
            var fact = "\(type.rawValue) · \(result.carries) for \(result.yards) yd"
            if type == .optionKeep || type == .optionGive {
                fact += " · \(result.firstDowns) first downs · \(result.contacts) charted contacts"
            }
            facts.append(fact)
        }
        let unknown = rushes - usage.runs.values.reduce(0) { $0 + $1.carries }
        if unknown > 0 { facts.append("\(unknown) earlier carries with uncharted type") }
        return facts
    }
}
