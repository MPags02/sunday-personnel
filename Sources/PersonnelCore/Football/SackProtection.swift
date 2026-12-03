import Foundation

/// The first release is the QB's scheduled release on the called read. A second read can extend it.
public enum SackTiming: String, Codable {
    case beforeFirstRelease, extendedPlay
}

public enum SackResponsibility: Equatable {
    case blocker(Int), extendedPlay, unassigned, uncharted
}

public extension PlayEvent {
    var sackResponsibility: SackResponsibility? {
        guard kind == .sack else { return nil }
        guard let pass, pass.result == .sacked, pass.chartedPressure, let timing = pass.sackTiming else { return .uncharted }
        if timing == .extendedPlay { return .extendedPlay }
        // The recorded rusher must have won his assigned lane against a blocker on this snap.
        guard pass.rushLane != nil, let blockerID, let rusherID,
              defenderID == rusherID || (pass.sackFinish != nil && pass.sackFinish?.firstID == defenderID),
              defensiveUnit.contains(rusherID) else { return .unassigned }
        let solePickup = pass.blitz?.helperPicksUp == true && pass.blitz?.rusherID == rusherID &&
            pass.blitz?.blockerID == blockerID && pass.pickup?.playerID == blockerID && offensiveUnit.contains(blockerID)
        guard offensiveUnit.dropFirst(2).prefix(5).contains(blockerID) || solePickup else { return .unassigned }
        return .blocker(blockerID)
    }

    var sackAllowedBy: Int? {
        if case .blocker(let id) = sackResponsibility { return id }
        return nil
    }
}

public struct SackProtection: Codable, Equatable {
    public private(set) var sets = 0, sacksAllowed = 0

    var sacksAllowedLabel: String {
        "\(sacksAllowed) \(sacksAllowed == 1 ? "sack" : "sacks") allowed"
    }

    mutating func record(sack: Bool) {
        sets += 1
        if sack { sacksAllowed += 1 }
    }

    mutating func add(_ other: Self) {
        sets += other.sets
        sacksAllowed += other.sacksAllowed
    }
}

public extension PlayerLine {
    var sacksAllowed: Int? { film?.sackProtection?.sacksAllowed }

    var protectionHeadline: String? {
        guard let film, film.passBlocks > 0 else { return nil }
        guard let sample = film.sackProtection, sample.sets > 0 else {
            return "Sacks allowed uncharted · \(film.passBlocks) pass \(film.passBlocks == 1 ? "block" : "blocks")"
        }
        let blocks = "\(sample.sets) charted pass \(sample.sets == 1 ? "block" : "blocks")"
        let uncharted = film.passBlocks - sample.sets
        return "\(sample.sacksAllowedLabel) · \(blocks)" + (uncharted > 0 ? " · \(uncharted) uncharted" : "")
    }
}

extension PlayerLine {
    var rookieProtectionEvidence: String? {
        if let film, film.passBlocks > 0 {
            guard let sacks = film.sackProtection, sacks.sets == film.passBlocks else { return protectionHeadline }
            // Older film charted only the first threat. That count remains comparable in mixed seasons.
            let allPressures = film.rushPressureSample?.passBlocks == film.passBlocks
            let pressures = allPressures ? film.pressuresAllowed : film.firstPressuresAllowed
            let pressureLabel = (allPressures ? "" : "first ") + (pressures == 1 ? "pressure" : "pressures")
            let matchups = film.passBlocks == 1 ? "matchup" : "matchups"
            return "\(sacks.sacksAllowedLabel) · \(pressures) \(pressureLabel) on \(film.passBlocks) charted \(matchups)"
        }
        guard snaps > 0 else { return nil }
        if specialSnaps == snaps { return "No offensive snaps" }
        if let linePassSnaps, linePassSnaps > 0 {
            return "No individual matchup charted on \(linePassSnaps) pass-blocking \(linePassSnaps == 1 ? "snap" : "snaps")"
        }
        return "Individual pass-block results uncharted"
    }
}
