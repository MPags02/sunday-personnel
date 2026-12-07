public extension PlayerLine {
    func headline(at position: Position?) -> String {
        if let position, let headline = positionalHeadline(at: position) { return headline }
        if let returns = specialTeamsReturnSummary { return returns }
        return recordedStatFacts(ledBy: nil, hideReturns: false).first ?? snapSummary(at: position)
    }

    internal func positionalHeadline(at position: Position) -> String? {
        switch position {
        case .ot, .og, .c:
            if let protectionHeadline { return protectionHeadline }
            if let snaps = linePassSnaps { return "\(snaps) recorded pass-blocking \(snaps == 1 ? "snap" : "snaps")" }
            let field = positionSnaps(at: position)
            return field > 0 ? "No charted pass blocks · \(field) offensive snaps" : nil
        case .qb, .rb, .wr, .te: return skillPositionHeadline(at: position)
        default: return defenseOrSpecialTeamsHeadline(at: position)
        }
    }

    func snapSummary(at position: Position?) -> String {
        if let count = linePassSnaps, let position, [.ot, .og, .c].contains(position) {
            let special = specialSnaps ?? 0
            let work = special > 0 ? "\(max(0, snaps - special)) offense · \(special) special teams snaps" : "\(snaps) snaps"
            return "\(work) · \(count) recorded in pass protection"
        }
        guard let specialSnaps, specialSnaps > 0, let position else { return "\(snaps) snaps" }
        let field = max(0, snaps - specialSnaps)
        switch position {
        case .p, .k: return "\(specialSnaps) special teams snaps"
        case .qb, .rb, .wr, .te, .ot, .og, .c: return "\(field) offense · \(specialSnaps) special teams snaps"
        default: return "\(field) defense · \(specialSnaps) special teams snaps"
        }
    }

    func headlineWithSnaps(at position: Position?) -> String {
        let line = headline(at: position), workload = snapSummary(at: position)
        return line == workload ? line : line + " · " + workload
    }
}

public extension Career {
    func latestStatSeason(for id: Int) -> (year: Int, line: PlayerLine)? {
        latestStatSeason(for: id, history: priorSeasons(id))
    }

    internal func latestStatSeason(for id: Int, history: @autoclosure () -> [PlayerSeason]) -> (year: Int, line: PlayerLine)? {
        if let current = statistics[id] { return (year, current) }
        if let last = history().last { return (last.year, last.line) }
        if let recent = market?.lastSeason[id] {
            return (market?.phase.preparesNextSeason == true ? year : year - 1, recent)
        }
        return nil
    }
}
