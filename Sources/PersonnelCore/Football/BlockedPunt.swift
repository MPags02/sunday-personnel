import Foundation

/// A punt the return unit got a hand on (#336). Spots are on the kicking team's scale, like the play's own spot.
public struct PuntBlock: Codable, Equatable {
    public let blockerID: Int
    /// The protector the blocker beat.
    public let protectorID: Int
    /// Return-unit players who rushed instead of holding up a gunner or fielding the kick.
    public let rushers: Int
    /// The touched ball still crossed the line of scrimmage and died where it came down.
    public let crossedLine: Bool
    /// Where the ball came to rest. Zero or less is the kicking team's end zone.
    public let looseSpot: Int
    /// Nil when no one recovered it: past the line, or out of bounds.
    public let recovererID: Int?
    public let recoveringClubID: Int
    /// How far the defender who recovered it carried it toward the kicking team's goal.
    public let returnYards: Int

    /// Six points for the return team: recovered in the end zone, or carried there.
    public var touchdown: Bool {
        !crossedLine && recovererID != nil && recoveringClubID != kickingClubID && looseSpot - returnYards <= 0
    }
    /// Dead in or out of the kicking team's own end zone in its own hands.
    public var safety: Bool { !crossedLine && looseSpot <= 0 && !touchdown }

    /// The kicking club, so the chart reads on its own.
    public let kickingClubID: Int

    /// Where the return team takes over on its own scale, or nil after a score.
    var receivingStart: Int? {
        if touchdown || safety { return nil }
        if crossedLine { return looseSpot >= 100 ? 20 : 100 - looseSpot }
        // On fourth down a ball the kicking team keeps behind the line is still a turnover on downs.
        return 100 - (looseSpot - returnYards)
    }
}

enum BlockedPunt {
    /// Return-unit slots: the returner, the two jammers, the two players who can double a gunner, then the box.
    static let boxSlots = 5...10
    /// Punt-unit slots that protect: the snapper and the shield, everyone but the punter and the gunners.
    static let protectorSlots = [1, 4, 5, 6, 7, 8, 9, 10]

    static func rushers(returning: [Athlete], help: (left: Bool, right: Bool)) -> [Athlete] {
        guard returning.count == 11 else { return [] }
        var rush = Array(returning[boxSlots])
        // A player not sent to double a gunner rushes instead.
        if !help.left { rush.append(returning[3]) }
        if !help.right { rush.append(returning[4]) }
        return rush
    }

    private static func rushRating(_ p: Athlete) -> Double {
        0.45 * p.skills.speed + 0.35 * p.skills.technique + 0.20 * p.skills.power
    }

    private static func holdRating(_ p: Athlete) -> Double {
        0.60 * p.skills.technique + 0.40 * p.skills.power
    }

    /// The share of punts this rush gets a hand on. Eight protectors handle six rushers; each player the return
    /// unit keeps out of gunner duty adds a rusher, until the eighth leaves the shield one-on-one across. A quick
    /// punter's get-off leaves the rush less time.
    static func chance(punter: Athlete, protection: [Athlete], rush: [Athlete]) -> Double {
        guard let best = rush.map(rushRating).max(), !protection.isEmpty else { return 0 }
        let hold = protection.map(holdRating).reduce(0, +) / Double(protection.count)
        let overload: Double
        switch rush.count {
        case ...6: overload = 1.0
        case 7: overload = 1.5
        default: overload = 2.2
        }
        let matchup = exp((best - hold) * 0.03)
        let getOff = exp(-(punter.skills.technique - 65) * 0.02)
        return min(0.05, baseRate * overload * matchup * getOff)
    }

    /// Calibrated once against the 2023-25 NFL regular seasons (27 blocks in 6,241 punts); the spread comes from
    /// the matchups above.
    static let baseRate = 0.0018

    /// Nil means the punt got away. Draws only from its own stream.
    static func resolve(punter: Athlete, coverage: [Athlete], returning: [Athlete], help: (left: Bool, right: Bool),
                        spot: Int, kickingClub: Int, receivingClub: Int, seed: UInt64) -> PuntBlock? {
        guard coverage.count == 11, returning.count == 11 else { return nil }
        var draw = RandomSource(seed: seed ^ 0x2f8b3c61d94e07a5)
        let protection = protectorSlots.map { coverage[$0] }
        let rush = rushers(returning: returning, help: help)
        guard draw.unit() < chance(punter: punter, protection: protection, rush: rush) else { return nil }

        // The rusher who gets there is more often the best one, and he beats the protector across from him.
        let ranked = rush.sorted { rushRating($0) == rushRating($1) ? $0.id < $1.id : rushRating($0) > rushRating($1) }
        let blocker = draw.unit() < 0.55 ? ranked[0] : ranked[draw.integer(0...(ranked.count - 1))]
        let protector = protection[draw.integer(0...(protection.count - 1))]
        func block(crossed: Bool, loose: Int, recoverer: Athlete?, club: Int, returned: Int = 0) -> PuntBlock {
            PuntBlock(blockerID: blocker.id, protectorID: protector.id, rushers: rush.count, crossedLine: crossed,
                      looseSpot: loose, recovererID: recoverer?.id, recoveringClubID: club, returnYards: returned,
                      kickingClubID: kickingClub)
        }
        // A hand on the ball off the foot can still send it past the line, where it dies for the return team.
        if draw.unit() < 0.12 {
            return block(crossed: true, loose: min(100, spot + draw.integer(2...15)), recoverer: nil, club: receivingClub)
        }
        // The punter stands about 14 yards deep. The ball caroms back from where it was hit.
        let loose = spot - draw.integer(4...17)
        if loose <= 0 {
            // In the end zone: the rush falls on it for six, or it is dead there or out the back for a safety.
            if draw.unit() < 0.45 {
                let recoverer = draw.unit() < 0.35 ? blocker : rush[draw.integer(0...(rush.count - 1))]
                return block(crossed: false, loose: 0, recoverer: recoverer, club: receivingClub)
            }
            let out = draw.unit() < 0.5
            return block(crossed: false, loose: 0, recoverer: out ? nil : protection[draw.integer(0...7)], club: kickingClub)
        }
        // A ball bouncing toward the sideline can leave the field before anyone secures it.
        if draw.unit() < 0.12 { return block(crossed: false, loose: loose, recoverer: nil, club: kickingClub) }
        let chaser = draw.unit() < 0.35 ? blocker : rush[draw.integer(0...(rush.count - 1))]
        let punterSide = draw.unit() < 0.4 ? punter : protection[draw.integer(0...7)]
        let defenseRecovers = draw.unit() < min(0.85, max(0.45, 0.66 + (chaser.skills.speed - punterSide.skills.speed) / 200))
        guard defenseRecovers else { return block(crossed: false, loose: loose, recoverer: punterSide, club: kickingClub) }
        var advance = 0
        if draw.unit() < 0.60 {
            // A scoop on the run. The gunners are 40 yards downfield, so the punter and the shield are all that is left.
            let pursuit = protection.reduce(0.0) { $0 + $1.skills.speed } / Double(protection.count)
            let breakaway = min(0.60, max(0.20, 0.45 + (chaser.skills.speed - pursuit) / 200))
            advance = draw.unit() < breakaway ? loose
                : min(loose - 1, draw.integer(0...12) + max(0, Int((chaser.skills.speed - pursuit) / 8)))
        }
        return block(crossed: false, loose: loose, recoverer: chaser, club: receivingClub, returned: max(0, advance))
    }
}
