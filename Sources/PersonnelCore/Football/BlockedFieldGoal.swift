import Foundation

/// A field goal a defender got a hand on. The kicker keeps the attempt. The loose ball is charted from the block.
public struct FieldGoalBlock: Codable, Equatable {
    public enum Lane: String, Codable { case interior = "Up the middle", edge = "Off the edge" }
    public let blockerID: Int
    /// The protector the blocker beat.
    public let protectorID: Int
    public let lane: Lane
    /// The touched ball still crossed the line of scrimmage and died where it came down.
    public let crossedLine: Bool
    /// Where the ball came to rest, on the kicking team's scale (the play's own spot).
    public let looseSpot: Int
    /// No one recovers a ball that crossed the line. The defense takes it where it stopped.
    public let recovererID: Int?
    public let recoveringClubID: Int
    /// How far the defender who recovered it carried it toward the kicking team's goal.
    public let returnYards: Int

    /// The defense's own yard line after the play, or nil when the defense scored or the kicking team kept it.
    var defensiveStart: Int? {
        if crossedLine { return looseSpot >= 100 ? 20 : 100 - looseSpot }
        let end = looseSpot - returnYards
        return end <= 0 ? nil : 100 - end
    }

    var touchdown: Bool { !crossedLine && recovererID != nil && looseSpot - returnYards <= 0 }
}

/// Blocked kicks come out of the attempts that fail. A make stays a make, so the kicker's accuracy by distance
/// is unchanged. A long kick has to be driven on a lower line, so the rush reaches more of them.
enum BlockedFieldGoal {
    /// The share of all attempts that this rush gets a hand on.
    static func chance(kicker: Placekicking, distance: Int, rush: KickRush) -> Double {
        // A kick near the edge of the kicker's carry leaves on a flatter line and is still low as it crosses the line.
        let effort = Double(distance) / kicker.carry
        let trajectory = 0.011 + 0.052 * (effort - 0.45)
        // A placekicker who is not a specialist needs more time to get the ball away.
        let operation = kicker.experience == .specialist ? 1.0 : 1.6
        let leverage = min(1.8, max(0.5, 1 + rush.leverage / 50))
        return min(0.08, max(0.004, trajectory) * operation * leverage)
    }

    /// Resolve a failed attempt. Nil means the kick simply missed.
    static func resolve(kicker: Placekicking, distance: Int, accuracy: Double, spot: Int,
                        protection: [Athlete], rush: [Athlete], kickingClub: Int, defendingClub: Int,
                        draw: inout RandomSource) -> FieldGoalBlock? {
        guard protection.count == 11, rush.count == 11 else { return nil }
        let matchup = KickRush(protection: protection, rush: rush, draw: &draw)
        let failed = max(0.001, 1 - accuracy)
        guard draw.unit() < min(1, chance(kicker: kicker, distance: distance, rush: matchup) / failed) else { return nil }

        let blocker = matchup.attacker
        // A penetrating interior hand meets the ball just past the line. An edge rusher gets it near the holder.
        let crossed = draw.unit() < (matchup.outside ? 0.10 : 0.25)
        if crossed {
            let landing = spot + draw.integer(3...20)
            return FieldGoalBlock(blockerID: blocker.id, protectorID: matchup.protector.id,
                                  lane: matchup.outside ? .edge : .interior, crossedLine: true,
                                  looseSpot: min(100, landing), recovererID: nil, recoveringClubID: defendingClub, returnYards: 0)
        }
        let looseSpot = max(1, spot - (matchup.outside ? draw.integer(6...16) : draw.integer(2...12)))
        // The blocker may run through and collect it. Otherwise the nearest defender races the holder and kicker.
        let defenseRecovers: Bool, recoverer: Athlete, ownBlock: Bool
        if draw.unit() < (matchup.outside ? 0.35 : 0.20) {
            defenseRecovers = true; recoverer = blocker; ownBlock = true
        } else {
            let chaser = rush[draw.integer(0...10)]
            let kickSide = protection[draw.integer(0...2)]
            defenseRecovers = draw.unit() < min(0.80, max(0.40, 0.60 + (chaser.skills.speed - kickSide.skills.speed) / 200))
            recoverer = defenseRecovers ? chaser : kickSide
            ownBlock = false
        }
        var advance = 0
        if defenseRecovers, draw.unit() < (ownBlock ? 0.70 : 0.50) {
            // A clean scoop. Most of the kicking unit is linemen, and the kicker is often the last man.
            let pursuit = protection.reduce(0.0) { $0 + $1.skills.speed } / Double(protection.count)
            let breakaway = min(0.40, max(0.08, 0.24 + (recoverer.skills.speed - pursuit) / 250))
            if draw.unit() < breakaway {
                advance = looseSpot
            } else {
                advance = min(looseSpot - 1, draw.integer(1...14) + max(0, Int((recoverer.skills.speed - pursuit) / 8)))
            }
        }
        return FieldGoalBlock(blockerID: blocker.id, protectorID: matchup.protector.id,
                              lane: matchup.outside ? .edge : .interior, crossedLine: false, looseSpot: looseSpot,
                              recovererID: recoverer.id, recoveringClubID: defenseRecovers ? defendingClub : kickingClub,
                              returnYards: max(0, advance))
    }
}

/// Blocked field goals and punts and their loose balls, from the blocking and recovering side.
public struct KickBlockLine: Codable, Equatable {
    public var blocks = 0, recoveries = 0, returnYards = 0, touchdowns = 0
    /// How many of `blocks` were punts (#336). Older boxes omit it.
    public var punts: Int?

    mutating func add(_ other: Self) {
        blocks += other.blocks
        if let incoming = other.punts { punts = (punts ?? 0) + incoming }
        recoveries += other.recoveries
        returnYards += other.returnYards
        touchdowns += other.touchdowns
    }

    var facts: [String] {
        var facts: [String] = []
        let puntBlocks = punts ?? 0, fieldGoalBlocks = blocks - puntBlocks
        if fieldGoalBlocks > 0 { facts.append("\(fieldGoalBlocks) blocked field \(fieldGoalBlocks == 1 ? "goal" : "goals")") }
        if puntBlocks > 0 { facts.append("\(puntBlocks) blocked \(puntBlocks == 1 ? "punt" : "punts")") }
        if recoveries > 0 {
            var recovered = "\(recoveries) blocked-kick \(recoveries == 1 ? "recovery" : "recoveries")"
            if returnYards > 0 { recovered += " · \(returnYards) return yd" }
            if touchdowns > 0 { recovered += " · \(touchdowns) TD" }
            facts.append(recovered)
        }
        return facts
    }
}
