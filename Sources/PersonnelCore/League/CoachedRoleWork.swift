/// The two inputs already used to credit a player's work in a staff assignment.
struct CoachedRoleWork: Codable, Equatable {
    var snaps = 0
    var assignments = 0

    init() {}

    init(_ line: PlayerLine, at position: Position) {
        snaps = line.positionSnaps(at: position)
        // Receivers get separate handling and strength work from the handoffs and blocks they took.
        assignments = position == .wr ? ReceiverGroundWork(line).routes : DevelopmentWork.assignment(position, line).count
    }

    mutating func add(_ work: Self) {
        snaps += work.snaps
        assignments += work.assignments
    }

    func weight(at position: Position) -> Double {
        if position == .k || position == .p { return Double(snaps) / 100 }
        return Double(snaps) / 900 + Double(assignments) / 180
    }
}

extension PlayerInstruction {
    func gameWorkAverage(at position: Position, _ value: (ClubInstruction) -> Double) -> Double {
        weightedGameAverage({ $0.weight(at: position) }, value)
    }

    func passingSnapAverage(_ value: (ClubInstruction) -> Double) -> Double {
        guard let club = terms.first?.staff.club, terms.allSatisfy({ $0.staff.club == club }) else { return average(value) }
        return weightedGameAverage({ Double($0.snaps) }, value)
    }

    private func weightedGameAverage(_ measure: (CoachedRoleWork) -> Double, _ value: (ClubInstruction) -> Double) -> Double {
        guard terms.count > 1 else { return average(value) }
        var weight = 0.0, total = 0.0
        for term in terms {
            guard let work = term.gameWork else { return average(value) }
            let amount = measure(work)
            weight += amount
            total += amount * value(term.staff)
        }
        return weight > 0 ? total / weight : average(value)
    }

    func onlyPlayedRole(at position: Position, club: Int) -> String? {
        let local = terms.filter { $0.staff.club == club }
        guard local.count > 1, local.allSatisfy({ $0.gameWork != nil && $0.staff.plan != nil }) else { return nil }
        let played = Set(local.compactMap { term -> String? in
            guard let work = term.gameWork, work.snaps > 0, let plan = term.staff.plan else { return nil }
            return PlayerRole.preferred(at: position, in: plan).name
        })
        return played.count == 1 ? played.first : nil
    }
}
