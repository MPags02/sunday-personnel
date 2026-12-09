import Foundation

/// Age lowers what a veteran's body and game can still reach. Each offseason past his position's
/// onset age, aging takes points off his hidden ceiling, and skills above the lowered ceiling fall to it.
/// Practice keeps a veteran at his ceiling but cannot hold him above it.
///
/// Positions age differently because they ask different things of the body: backs absorb the most
/// contact and live on burst, corners and linebackers on speed and change of direction, while linemen,
/// passers and kickers lean on technique and reading the game, which last longer.
enum Aging {
    struct Profile {
        /// The first offseason in which aging lowers the ceiling.
        let onset: Int
        /// Overall points lost per year, per year past onset, for an average year.
        let slope: Double
    }

    static func profile(_ position: Position) -> Profile {
        switch position {
        case .rb: return Profile(onset: 27, slope: 0.85)
        case .cb, .lb: return Profile(onset: 28, slope: 0.75)
        case .wr, .s, .edge: return Profile(onset: 29, slope: 0.7)
        case .te, .dt: return Profile(onset: 29, slope: 0.6)
        case .ot, .og, .c: return Profile(onset: 30, slope: 0.55)
        case .qb: return Profile(onset: 32, slope: 0.55)
        case .k, .p: return Profile(onset: 34, slope: 0.35)
        }
    }

    /// How hard age falls on each skill. The body goes first; the mind and hands last.
    static let skillShare: [(PersonnelSkill, Double)] = [
        (.speed, 1.4), (.power, 1.0), (.stamina, 1.0), (.hands, 0.5), (.technique, 0.5), (.awareness, 0.25)
    ]

    /// A player's own constitution, fixed for his career: 0 ages early and fast, 1 ages late and slowly.
    /// It comes from a hash of who he is, so it never touches a random stream and stays the same every season.
    static func longevity(of player: Athlete) -> Double {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(player.id)|\(player.name)".utf8 { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        var mix = RandomSource(seed: hash ^ 0x2a5b_7e91_c3d4_0f68)
        return mix.unit()
    }

    /// Most players age close to their position's norm and some a year early. About one in ten starts
    /// three or four years late and declines more slowly: the back or tight end still great at 32 or 33.
    static func onsetShift(longevity: Double) -> Int {
        Int((-1 + 5 * pow(longevity, 3)).rounded())
    }

    static func slopeFactor(longevity: Double) -> Double {
        1.25 - 0.6 * longevity
    }

    /// The expected overall loss this offseason before the year's luck. Without a longevity, the position's norm.
    static func expectedLoss(age: Int, position: Position, longevity: Double? = nil) -> Double {
        let profile = profile(position)
        let onset = profile.onset + (longevity.map(onsetShift) ?? 0)
        guard age >= onset else { return 0 }
        return profile.slope * (longevity.map(slopeFactor) ?? 1) * Double(age - onset + 1)
    }

    /// What a club expects an aging player to have lost, on average, over the next two seasons: the position's
    /// norm, since nobody outside knows how a given player will age. A club weighs this when a reserve's roster
    /// place is as much about next year as this one.
    static func reserveOutlook(age: Int, position: Position) -> Double {
        let next = expectedLoss(age: age + 1, position: position)
        return (next + next + expectedLoss(age: age + 2, position: position)) / 2
    }

    /// Per-skill ceiling losses for this offseason. `luck` is a uniform draw: most years are ordinary,
    /// some veterans barely slip and others fall off sharply, so a rare great player still plays well into his thirties.
    static func skillLosses(age: Int, position: Position, luck: Double, longevity: Double? = nil) -> Skills {
        let overall = expectedLoss(age: age, position: position, longevity: longevity) * (0.25 + 1.5 * luck)
        return skillLosses(overall: overall, position: position)
    }

    /// What a player of this age has already lost to age in an ordinary career at his position:
    /// the norm for each offseason from his position's onset to last spring. A new league's veterans open with it.
    static func lossesSoFar(age: Int, position: Position) -> Skills {
        let onset = profile(position).onset
        let overall = age > onset ? (onset..<age).reduce(0.0) { $0 + expectedLoss(age: $1, position: position) } : 0
        return skillLosses(overall: overall, position: position)
    }

    /// Spreads an overall loss across the skills, the body first.
    private static func skillLosses(overall: Double, position: Position) -> Skills {
        var losses = Skills(power: 0, speed: 0, technique: 0, awareness: 0, hands: 0, stamina: 0)
        guard overall > 0 else { return losses }
        var unit = Skills(power: 0, speed: 0, technique: 0, awareness: 0, hands: 0, stamina: 0)
        for (skill, share) in skillShare { unit[keyPath: skill.key] = share }
        // Scale the shares so the position's own overall falls by the intended amount.
        let perPoint = overall / unit.grade(at: position)
        for (skill, share) in skillShare { losses[keyPath: skill.key] = share * perPoint }
        return losses
    }
}
