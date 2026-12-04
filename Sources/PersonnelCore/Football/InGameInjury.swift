import Foundation

/// Injuries come from exposure (#332). Every player on the field carries his own risk on each snap,
/// set by what he did on the play (carrying, tackling, blocking in the trenches, getting hit as a passer),
/// how tired he is and how old he is. How long he is out comes from the kind of injury he suffered (#333).
enum InGameInjury {
    /// Risk of an injury of any kind (including one that only ends his game) per unit of exposure on one snap.
    /// Loads are relative: a player away from the ball carries about 0.45, a tackled ball carrier 2.2 or more.
    static let snapRisk = 0.00118

    struct Exposure: Equatable {
        let player: Athlete
        let offense: Bool
        let risk: Double
    }

    /// Each player's injury risk on a scrimmage snap. The ball carrier and the defenders who bring him down
    /// carry the most, linemen carry a steady load, and players away from the ball carry the least.
    static func exposures(offense: [Athlete], defense: [Athlete], passer: Int, play: PlayEvent,
                          wear: [Int: Double]) -> [Exposure] {
        let carrier: Int?
        switch play.kind {
        case .run, .scramble, .fumble: carrier = play.carrierID
        case .completion: carrier = play.targetID
        case .sack: carrier = passer
        case .interception: carrier = nil
        default: carrier = nil
        }
        let slid = play.readOption?.slid == true || play.pass?.scrambleSlide == true
        let run = play.pass == nil && [.run, .fumble].contains(play.kind)
        var tacklers: [Int: Double] = [:]
        if let tackle = play.tackle {
            tacklers[tackle.playerID] = 2.0
            if let assist = tackle.assistID { tacklers[assist] = 1.6 }
        }
        if let contact = play.firstRunContact, tacklers[contact.defenderID] == nil { tacklers[contact.defenderID] = 1.6 }
        if let defender = play.defenderID, tacklers[defender] == nil {
            switch play.kind {
            case .sack, .fumble: tacklers[defender] = 2.0
            case .completion, .incompletion, .interception: tacklers[defender] = 0.9
            default: break
            }
        }
        func trench(_ position: Position) -> Bool { [.ot, .og, .c, .edge, .dt].contains(position) }
        func load(_ player: Athlete, offense attacking: Bool) -> Double {
            if attacking {
                if player.id == carrier {
                    if slid { return 0.8 }
                    if player.id == passer && play.kind == .sack { return 3.0 }
                    // A longer gain is more time in the open field and a harder collision at the end.
                    return 2.2 + min(1.0, Double(max(0, play.yards)) / 25)
                }
                if player.id == passer { return play.pass?.pressured == true ? 0.9 : 0.35 }
                if trench(player.position) { return run ? 0.85 : 0.65 }
                switch player.position {
                case .te: return run ? 0.8 : 0.55
                case .rb: return run ? 0.6 : 0.5
                default: return 0.45
                }
            }
            if let tackling = tacklers[player.id] { return tackling + (trench(player.position) ? 0.3 : 0) }
            if trench(player.position) { return run ? 0.65 : 0.55 }
            switch player.position {
            case .lb: return run ? 0.85 : 0.6
            case .s: return run ? 0.6 : 0.5
            default: return 0.45
            }
        }
        return offense.map { Exposure(player: $0, offense: true, risk: risk(load($0, offense: true), $0, wear)) }
            + defense.map { Exposure(player: $0, offense: false, risk: risk(load($0, offense: false), $0, wear)) }
    }

    /// Players on a kick unit sprint into open-field collisions. The returner and whoever brings him down
    /// carry the most. A kick that is never returned leaves only light line contact.
    static func kickExposures(kicking: [Athlete], receiving: [Athlete], play: PlayEvent, specialist: Int,
                              wear: [Int: Double]) -> [Exposure] {
        let returned = play.returnerID != nil && play.returnYards != nil
        let tackler = play.puntStopID ?? play.puntChart?.returnTacklerID ?? play.tackle?.playerID
        let field = play.kind == .fieldGoal || play.kind == .missedKick
        func load(_ player: Athlete, kickingSide: Bool) -> Double {
            // Kickers and punters on the unit (the holder, a kickoff specialist) keep their own roll.
            if player.id == specialist || [.k, .p].contains(player.position) { return 0 }
            if field { return [.ot, .og, .c, .edge, .dt, .te].contains(player.position) ? 0.8 : 0.3 }
            if !returned { return 0.35 }
            if player.id == play.returnerID { return 2.8 + min(1.0, Double(max(0, play.returnYards ?? 0)) / 30) }
            if player.id == tackler { return 2.4 }
            return kickingSide ? 1.4 : 1.1
        }
        return kicking.map { Exposure(player: $0, offense: false, risk: risk(load($0, kickingSide: true), $0, wear)) }
            + receiving.map { Exposure(player: $0, offense: true, risk: risk(load($0, kickingSide: false), $0, wear)) }
    }

    /// Fatigue and age raise every load. A tired body strains and gets caught in bad positions.
    static func risk(_ load: Double, _ player: Athlete, _ wear: [Int: Double]) -> Double {
        let tired = 1 + 0.5 * min(1.5, max(0, wear[player.id, default: 0]))
        let aging = 1 + 0.025 * Double(max(0, player.age - 28))
        return load * tired * aging * snapRisk
    }

    /// At most one injury is recorded per play. The draw walks the players' risks in order, so a snap with
    /// more bodies in collisions is more likely to hurt someone, and the most exposed player most often.
    static func select(_ exposures: [Exposure], draw: Double) -> Exposure? {
        var ticket = draw
        for exposure in exposures {
            ticket -= exposure.risk
            if ticket < 0 { return exposure }
        }
        return nil
    }

    /// Who on one unit is hurt, given that someone on it is: each player in proportion to his exposure.
    static func player(in unit: [Athlete], offense: Bool, passer: Int, play: PlayEvent, draw: Double,
                       wear: [Int: Double] = [:]) -> Athlete {
        let list = offense ? exposures(offense: unit, defense: [], passer: passer, play: play, wear: wear)
            : exposures(offense: [], defense: unit, passer: passer, play: play, wear: wear)
        let total = list.reduce(0) { $0 + $1.risk }
        return select(list, draw: draw * total)?.player ?? unit[unit.count - 1]
    }

    /// The kind of injury sets how long a player is out. Contact in games produces many bruises that end
    /// only the game, short sprains and strains, and a tail of fractures, surgical tears and ruptures.
    typealias Kind = InjuryKind

    /// `kind` picks the injury, `length` places it within that injury's recovery range, and `rounding`
    /// settles a fractional week. Better medical staff shortens recoveries; players past 30 heal slower.
    static func weeks(kind kindDraw: Double, length: Double, rounding: Double, treatment: Double, age: Int,
                      practice: Bool = false) -> Int {
        injury(kind: kindDraw, length: length, rounding: rounding, treatment: treatment, age: age, practice: practice).weeks
    }

    /// The injury and the weeks it costs. The kind is saved with the injury and shown to the GM (#353).
    static func injury(kind kindDraw: Double, length: Double, rounding: Double, treatment: Double, age: Int,
                       practice: Bool = false) -> (kind: InjuryKind, weeks: Int) {
        let kind = Kind.draw(kindDraw, from: practice ? Kind.practice : Kind.game)
        let base = kind.baseWeeks(length)
        guard base > 0 else { return (kind, practice ? 1 : 0) }
        let scaled = Double(base) * kind.recoveryFactor(treatment: treatment, age: age)
        let whole = Int(scaled)
        return (kind, max(practice ? 1 : 0, whole + (rounding < scaled - Double(whole) ? 1 : 0)))
    }

    static func weeks(draw: Double, treatment: Double, kicking: Bool, age: Int) -> Int {
        injury(draw: draw, treatment: treatment, kicking: kicking, age: age).weeks
    }

    static func injury(draw: Double, treatment: Double, kicking: Bool, age: Int) -> (kind: InjuryKind, weeks: Int) {
        if kicking {
            // Specialist surveillance found mostly brief absences, with a small long-rehab group.
            if draw >= 0.93 { return (.surgicalTear, 8 + Int((draw - 0.93) / 0.07 * 20)) }
            let shorter = max(0, Int(pow(draw / 0.93, 1.8) * 7 - (treatment - 0.65)))
            let weeks = shorter + (age > 30 && shorter >= 1 ? 1 : 0)
            // A kicking leg's injuries are muscle strains of growing severity.
            return (weeks <= 1 ? .mildStrain : .moderateStrain, weeks)
        }
        var split = RandomSource(seed: UInt64(draw * 9_007_199_254_740_992) ^ 0x3c6ef372fe94f82b)
        return injury(kind: draw, length: split.unit(), rounding: split.unit(), treatment: treatment, age: age)
    }
}

/// What a player hurt (#332), saved with the injury and shown to the GM (#353).
public enum InjuryKind: String, Codable, CaseIterable {
    case contusion, concussion, mildStrain, moderateStrain, fracture, surgicalTear, rupture

    public var name: String {
        switch self {
        case .contusion: return "Bruise"
        case .concussion: return "Concussion"
        case .mildStrain: return "Mild sprain or strain"
        case .moderateStrain: return "Sprain or strain"
        case .fracture: return "Fracture"
        case .surgicalTear: return "Torn ligament, surgery"
        case .rupture: return "Ruptured ligament or tendon"
        }
    }

    /// Shares of injuries suffered in games. NFL injury reports (2022-24) show about a third of missed-time
    /// injuries cost one game and a quarter cost eight or more.
    static let game: [(InjuryKind, Double)] = [(.contusion, 0.36), (.concussion, 0.07), (.mildStrain, 0.24),
        (.moderateStrain, 0.13), (.fracture, 0.06), (.surgicalTear, 0.06), (.rupture, 0.08)]
    /// Practice injuries that cost time lean to soft tissue. Bruises that only cut a practice short are not recorded.
    static let practice: [(InjuryKind, Double)] = [(.concussion, 0.04), (.mildStrain, 0.5), (.moderateStrain, 0.25),
        (.fracture, 0.06), (.surgicalTear, 0.07), (.rupture, 0.08)]

    static func draw(_ draw: Double, from table: [(InjuryKind, Double)]) -> InjuryKind {
        var ticket = draw * table.reduce(0) { $0 + $1.1 }
        for (kind, share) in table {
            ticket -= share
            if ticket < 0 { return kind }
        }
        return table[table.count - 1].0
    }

    /// Weeks out before treatment and age, from a uniform draw.
    func baseWeeks(_ u: Double) -> Int {
        func pick(_ table: [(Int, Double)]) -> Int {
            var ticket = u
            for (weeks, share) in table {
                ticket -= share
                if ticket < 0 { return weeks }
            }
            return table[table.count - 1].0
        }
        func span(_ low: Int, _ high: Int) -> Int { low + min(high - low, Int(u * Double(high - low + 1))) }
        switch self {
        case .contusion: return pick([(0, 0.85), (1, 0.15)])
        case .concussion: return pick([(0, 0.15), (1, 0.5), (2, 0.2), (3, 0.08), (4, 0.04), (6, 0.03)])
        case .mildStrain: return pick([(1, 0.55), (2, 0.3), (3, 0.15)])
        case .moderateStrain: return pick([(2, 0.12), (3, 0.2), (4, 0.25), (5, 0.18), (6, 0.15), (7, 0.1)])
        case .fracture: return span(4, 12)
        case .surgicalTear: return span(9, 24)
        case .rupture: return span(30, 55)
        }
    }

    /// Better medical staff shortens recoveries; players past 30 heal slower from anything beyond a bruise or mild strain.
    func recoveryFactor(treatment: Double, age: Int) -> Double {
        var factor = 1 + 0.4 * (0.65 - treatment)
        if self != .contusion && self != .mildStrain { factor += 0.03 * Double(max(0, age - 30)) }
        return factor
    }

    /// Shortest and longest base absence for this kind, before treatment and age.
    var baseRange: ClosedRange<Int> { baseWeeks(0)...baseWeeks(0.999_999) }
}

/// The medical staff's opening estimate for an injury: a range of games, not the exact return (#353).
public struct MedicalEstimate: Codable, Equatable {
    public let low, high: Int

    /// A sharper staff narrows the range. The real absence sits somewhere inside it, not at a fixed point,
    /// so the range never gives away the exact week. Draws come from their own stream.
    static func opening(kind: InjuryKind, weeks: Int, treatment: Double, age: Int, seed: UInt64) -> Self {
        var draw = RandomSource(seed: seed ^ 0x51ed270b2ad8b71f)
        let base = kind.baseRange, factor = kind.recoveryFactor(treatment: treatment, age: age)
        let span = Double(base.upperBound - base.lowerBound) * factor
        // A strong staff (treatment near 0.9) sees about a third of the kind's range, a weak one (0.4) about two thirds.
        let width = max(weeks <= 1 ? 1 : 2, Int((span * min(0.8, max(0.25, 1.05 - treatment))).rounded()))
        let below = draw.integer(0...width)
        let low = max(weeks == 0 ? 0 : 1, weeks - below)
        return Self(low: low, high: max(weeks, low + width))
    }

    /// The range left after `elapsed` games, never below one game while the player is still out.
    func remaining(after elapsed: Int) -> ClosedRange<Int> {
        let low = max(1, self.low - elapsed)
        return low...max(low, high - elapsed)
    }
}
