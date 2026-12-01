import Foundation

public struct LossTackles: Equatable, Codable {
    public internal(set) var rushes = 0, catches = 0, sacks = 0
    public internal(set) var complete = true
    public var total: Int { rushes + catches + sacks }

    var summary: String? {
        guard total > 0 else { return nil }
        var parts = ["\(total) recorded"]
        if rushes > 0 { parts.append("\(rushes) \(rushes == 1 ? "run" : "runs")") }
        if catches > 0 { parts.append("\(catches) \(catches == 1 ? "catch" : "catches")") }
        if sacks > 0 { parts.append("\(sacks) \(sacks == 1 ? "sack" : "sacks")") }
        if !complete { parts.append("Some games uncharted") }
        return parts.joined(separator: " · ")
    }

    mutating func add(_ other: Self) {
        rushes += other.rushes
        catches += other.catches
        sacks += other.sacks
        complete = complete && other.complete
    }
}

extension PlayerLine {
    /// A dated unit record can rule out defensive work in an offensive-only season.
    /// Old lines without assignments cannot establish which side a field snap was on.
    var mayHaveUnchartedLossTackles: Bool {
        guard lossTackles == nil, snaps > (specialSnaps ?? 0) else { return false }
        return schemeSnaps?.keys.contains(where: { $0.hasPrefix("defense/") }) ?? true
    }
}

extension PlayEvent {
    /// Credit the primary defender on the final scrimmage loss. A shared sack gives
    /// each rusher half a sack and an assist, with no individually credited loss tackle.
    var tacklerForLoss: Int? {
        guard yards < 0 else { return nil }
        if kind == .sack {
            guard let finish = pass?.sackFinish, finish.sharedID == nil,
                  defensiveUnit.contains(finish.firstID) else { return nil }
            if points == 2, scoringTeam != nil, scoringTeam != offenseID, spot + yards == 0 {
                return finish.firstID
            }
            guard tackleEligible, tackle?.playerID == finish.firstID else { return nil }
            return finish.firstID
        }
        guard [.run, .scramble, .completion].contains(kind), tackleEligible,
              let id = tackle?.playerID, defensiveUnit.contains(id) else { return nil }
        return id
    }
}
