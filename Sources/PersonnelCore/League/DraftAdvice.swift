import Foundation

/// The staff's case for one available prospect on the GM's draft board.
public struct DraftAdvice: Identifiable, Equatable {
    /// The prospect's id.
    public let id: Int
    /// Draft value in the units every club's draft room uses. Higher is better.
    public let score: Double
    /// The job the staff sees for him on this roster, in a few words.
    public let reason: String
}

extension DraftCapital {
    /// What a selection costs when the position room has no seat for him. A prospect who would not make the room
    /// costs the most; one who would only edge out the last reserve of a full room costs a little; anyone who can
    /// make a room short of its working depth is worth extra, starter or reserve, so an emptier room never makes
    /// the same prospect worth less (#596).
    static func crowding(grade: Int, room: [Int], at position: Position, seats: Int) -> Double {
        let capacity = position.rosterSize
        let ahead = room.filter { $0 >= grade }.count
        if ahead >= capacity { return min(16, 8 + Double(room[capacity - 1] - grade)) }
        let short: Double = room.count < position.minimumRosterDepth ? -3 : 0
        guard ahead >= seats else { return short }
        if room.count >= capacity { return max(0, 5 - Double(grade - room[capacity - 1]) * 0.5) }
        return short
    }
}

public extension Career {
    /// The GM staff's recommendation for his next selection, best first (#498).
    ///
    /// It weighs what every club's draft room weighs: what the position is worth, the starter the prospect would
    /// have to beat, the veteran or later prospect who could do the same job, and his scouted room to grow. It also
    /// counts the seats in the position room, so a club does not spend picks on a second punter or a fifth back.
    /// The GM's own roster is judged by true ratings; prospects only by his staff's scouting read. It takes no
    /// random draw and changes nothing.
    func staffDraftAdvice(for club: Int) -> [DraftAdvice] {
        guard let board = draft, clubs.indices.contains(club) else { return [] }
        let team = clubs[club]
        let plan = team.plan
        let depth = Dictionary(grouping: team.includingInjuredReserve(market?.reserves) { staffGrade(of: $0, for: club) }.players,
                               by: \.position)
        let rooms = depth.mapValues { players in players.map { staffGrade(of: $0, for: club) }.sorted(by: >) }
        let veteran = affordableDraftAlternatives(for: team)
        let quarterbacks = draftIncumbentGrades((depth[.qb] ?? []).filter {
            (market?.contracts[$0.id]?.years ?? 0) + (market?.extensions[$0.id]?.years ?? 0) > 0
        }, at: .qb, for: club)
        let floor = draftJobFloors(for: team, depth: depth, quarterbacks: quarterbacks)
        let pairing = tightEndPairing(for: team, room: depth[.te] ?? [])

        // The advice is for the GM's next selection. "Later" is who should still be there at the one after it.
        let turns = board.order.indices.filter { $0 >= board.cursor && board.order[$0].owner == club }
        let following = turns.dropFirst().first.map { $0 + 1 } ?? 225
        let open = board.board.filter { $0.teamID == nil }
        var reports: [Int: ScoutingEstimate] = [:]
        var later: [Position: [(id: Int, grade: Int)]] = [:]
        for prospect in open {
            let report = prospectEstimate(for: prospect, observer: club, role: prospect.evaluationRole(in: plan))
            reports[prospect.id] = report
            if (prospect.publicRank ?? 0) >= following {
                later[prospect.athlete.position, default: []].append((id: prospect.id, grade: report.midpoint))
            }
        }
        for position in Position.allCases {
            later[position]?.sort { a, b in a.grade == b.grade ? a.id < b.id : a.grade > b.grade }
        }

        let ranked: [(advice: DraftAdvice, rank: Int)] = open.map { prospect in
            let position = prospect.athlete.position
            let report = reports[prospect.id]!
            let estimated = report.midpoint
            let seats = position.startingJobs(in: plan)
            let alternative = later[position]?.first { $0.id != prospect.id }?.grade
            var roleValue = DraftCapital.competition(grade: estimated, at: position, seats: seats, incumbent: floor[position] ?? 43,
                                                    veteran: veteran[position], later: alternative)
            var partner = false
            if position == .te, let pairing {
                let fit = prospectEstimate(for: prospect, observer: club, role: pairing.partner).midpoint
                let value = pairing.draftValue(fit: fit)
                if value > roleValue { roleValue = value; partner = value > 0 }
            }
            let reserve = position == .qb ? DraftCapital.quarterbackReserveCompetition(report, rankedRoom: quarterbacks) : 0
            let upside = potentialRead(of: prospect, observer: club)
            let projected = estimated + Int((Double(upside.midpoint - estimated) * DraftCapital.upsideWeight).rounded())
            let room = rooms[position] ?? []
            let crowding = DraftCapital.crowding(grade: estimated, room: room, at: position, seats: seats)
            let score = DraftCapital.talent(projected, at: position) + roleValue - reserve
                + DraftCapital.scarcity(grade: estimated, alternative: alternative) - crowding

            let name = position.rawValue
            let ahead = room.filter { $0 >= estimated }.count
            let reason: String
            if ahead < seats {
                reason = room.count < seats ? "Fills an open starting job at \(name)" : "Projects to start at \(name)"
            } else if partner {
                reason = "Fits the second tight end job"
            } else if ahead >= position.rosterSize {
                reason = "No room at \(name): \(room.count) on the roster grade higher"
            } else if room.count < position.rosterSize {
                reason = "Adds depth at \(name): \(room.count) of \(position.rosterSize) seats filled"
            } else {
                reason = "Would push for a reserve seat at \(name)"
            }
            return (DraftAdvice(id: prospect.id, score: score, reason: reason), prospect.publicRank ?? Int.max)
        }
        return ranked.sorted { a, b in
            if a.advice.score != b.advice.score { return a.advice.score > b.advice.score }
            return a.rank != b.rank ? a.rank < b.rank : a.advice.id < b.advice.id
        }.map(\.advice)
    }
}
