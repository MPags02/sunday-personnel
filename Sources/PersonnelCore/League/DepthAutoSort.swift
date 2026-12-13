import Foundation

/// What an auto sort of the GM's depth chart would change, shown before he confirms it (#586).
public struct DepthSortPreview {
    /// A starting job that changes hands.
    public struct StarterChange: Identifiable {
        public let position: Position
        public let starter: Athlete
        public let replaced: Athlete
        public var id: Int { starter.id }
    }

    /// The positions whose order changes.
    public let positions: [Position]
    public let starters: [StarterChange]
    /// Players who end up at a different depth rank.
    public let moved: Int
    public var changesNothing: Bool { positions.isEmpty }
}

public extension Career {
    /// The GM's own club sorted at one position: healthy players ahead of injured ones, then by true overall (#237,
    /// a club judges its own roster exactly), then by fit for the coordinator's assignment at the position, then
    /// by the order the GM already had.
    func autoDepthOrder(for club: Int, at position: Position) -> [Athlete] {
        let team = clubs[club]
        let role = PlayerRole.preferred(at: position, in: team.plan)
        let current = team.depth(at: position)
        let keys = current.enumerated().map { rank, player in
            depthSortKey(player, club: club, role: role, healthy: player.weeksOut == 0, rank: rank)
        }
        return keys.sorted { $0.outranks($1) }.map(\.player)
    }

    /// The sort reads the club's own grade and skills through `staffGrade` and `staffSkills`, the same source as
    /// the overall on the depth chart (`proScoutingReport`, `displayedProGrade`). For a player on the club's roster
    /// or injured reserve all three are his true ratings (`rosterKnowledge`), so the order always matches the
    /// numbers the GM sees.
    private func depthSortKey(_ player: Athlete, club: Int, role: PlayerRole, healthy: Bool, rank: Int) -> DepthSortKey {
        let grade = staffGrade(of: player, for: club)
        return DepthSortKey(player: player, healthy: healthy, grade: grade,
                            fit: role.estimate(player, baseline: grade, read: staffSkills(of: player, for: club)), rank: rank)
    }

    /// The changes `autoSortDepthChart` would make. `positions` nil means the whole chart.
    func depthSortPreview(for club: Int, positions: [Position]? = nil) -> DepthSortPreview {
        let team = clubs[club]
        var changed: [Position] = [], starters: [DepthSortPreview.StarterChange] = [], moved = 0
        for position in positions ?? Position.allCases {
            let before = team.depth(at: position), after = autoDepthOrder(for: club, at: position)
            guard before.map(\.id) != after.map(\.id) else { continue }
            changed.append(position)
            moved += zip(before, after).filter { $0.id != $1.id }.count
            // A game already passes over an injured player, so the starters today are the first healthy ones.
            let jobs = position.startingJobs(in: team.plan)
            let playing = before.filter { $0.weeksOut == 0 }.prefix(jobs)
            let next = after.filter { $0.weeksOut == 0 }.prefix(jobs)
            let promoted = next.filter { player in !playing.contains { $0.id == player.id } }
            let displaced = playing.filter { player in !next.contains { $0.id == player.id } }
            for (starter, replaced) in zip(promoted, displaced) {
                starters.append(.init(position: position, starter: starter, replaced: replaced))
            }
        }
        return DepthSortPreview(positions: changed, starters: starters, moved: moved)
    }

    /// Each starting job that changes hands as a line for the confirmation: "QB · Omar Kim (81 OVR) starts
    /// ahead of Sam Lee (78 OVR)". These are the club's own players, so the overalls are their true ratings.
    func depthSortLines(_ preview: DepthSortPreview, club: Int) -> [String] {
        preview.starters.map { change in
            let healthy = change.replaced.weeksOut == 0 && change.starter.weeksOut == 0
            return "\(change.position.rawValue) · \(inlineNameWithOverall(change.starter, observer: club)) starts "
                + "\(healthy ? "ahead of" : "in place of") \(inlineNameWithOverall(change.replaced, observer: club))"
        }
    }

    /// Replaces the GM's order with `autoDepthOrder`, at the positions named or everywhere. Only the GM asks for
    /// this; nothing in the calendar calls it, so his chart never changes on its own.
    mutating func autoSortDepthChart(for club: Int, positions: [Position]? = nil) {
        for position in positions ?? Position.allCases {
            let order = autoDepthOrder(for: club, at: position)
            let slots = clubs[club].players.indices.filter { clubs[club].players[$0].position == position }
            for (slot, player) in zip(slots, order) where clubs[club].players[slot].id != player.id {
                clubs[club].players[slot] = player
            }
            // A player on injured reserve comes back to the place his overall earns in the sorted order.
            guard let reserves = market?.reserves, let injured = reserves.injured[club] else { continue }
            let returning = injured.filter { $0.position == position && reserves.depthBeforeInjury?[$0.id] != nil }
            guard !returning.isEmpty else { continue }
            let role = PlayerRole.preferred(at: position, in: clubs[club].plan)
            func key(_ player: Athlete, healthy: Bool, rank: Int) -> DepthSortKey {
                depthSortKey(player, club: club, role: role, healthy: healthy, rank: rank)
            }
            var depth = order.enumerated().map { key($1, healthy: $1.weeksOut == 0, rank: $0) }
            for player in returning.sorted(by: { $0.id < $1.id }) {
                let own = key(player, healthy: true, rank: Int.max)
                depth.insert(own, at: depth.firstIndex { own.outranks($0) } ?? depth.count)
            }
            market?.reserves?.rememberReturnOrder(depth.map(\.player), returning: returning)
        }
    }
}

private struct DepthSortKey {
    let player: Athlete
    let healthy: Bool
    let grade, fit, rank: Int

    func outranks(_ other: DepthSortKey) -> Bool {
        if healthy != other.healthy { return healthy }
        if grade != other.grade { return grade > other.grade }
        if fit != other.fit { return fit > other.fit }
        return rank < other.rank
    }
}
