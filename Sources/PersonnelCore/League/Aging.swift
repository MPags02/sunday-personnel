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

    /// The expected overall loss this offseason before the year's luck.
    static func expectedLoss(age: Int, position: Position) -> Double {
        let profile = profile(position)
        guard age >= profile.onset else { return 0 }
        return profile.slope * Double(age - profile.onset + 1)
    }

    /// Per-skill ceiling losses for this offseason. `luck` is a uniform draw: most years are ordinary,
    /// some veterans barely slip and others fall off sharply, so a rare great player still plays well into his thirties.
    static func skillLosses(age: Int, position: Position, luck: Double) -> Skills {
        var losses = Skills(power: 0, speed: 0, technique: 0, awareness: 0, hands: 0, stamina: 0)
        let overall = expectedLoss(age: age, position: position) * (0.25 + 1.5 * luck)
        guard overall > 0 else { return losses }
        var unit = Skills(power: 0, speed: 0, technique: 0, awareness: 0, hands: 0, stamina: 0)
        for (skill, share) in skillShare { unit[keyPath: skill.key] = share }
        // Scale the shares so the position's own overall falls by the intended amount.
        let perPoint = overall / unit.grade(at: position)
        for (skill, share) in skillShare { losses[keyPath: skill.key] = share * perPoint }
        return losses
    }
}
