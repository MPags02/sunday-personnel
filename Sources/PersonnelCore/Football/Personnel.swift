import Foundation

public enum Position: String, CaseIterable, Codable, Identifiable {
    case qb = "QB", rb = "RB", wr = "WR", te = "TE", ot = "OT", og = "OG", c = "C"
    case edge = "EDGE", dt = "DT", lb = "LB", cb = "CB", s = "S", k = "K", p = "P"
    public var id: Self { self }

    var typicalSpeedAdjustment: Double {
        switch self {
        case .ot, .og, .c, .dt: return -Skills.lineMovementOffset
        default: return 0
        }
    }

    public var rosterSize: Int {
        switch self {
        case .qb: return 3
        case .rb: return 4
        case .wr, .cb: return 6
        case .te: return 3
        case .ot, .og, .dt, .s: return 4
        case .c: return 2
        case .edge: return 5
        case .lb: return 6
        case .k, .p: return 1
        }
    }
}

/// Ratings describe the player's position. For a QB, technique measures placement
/// and awareness measures processing. For a tackle they measure hand use and recognition.
public struct Skills: Codable, Equatable {
    public var power, speed, technique, awareness, hands, stamina: Double
    public init(power: Double, speed: Double, technique: Double, awareness: Double, hands: Double, stamina: Double) {
        self.power = power
        self.speed = speed
        self.technique = technique
        self.awareness = awareness
        self.hands = hands
        self.stamina = stamina
    }

    public func grade(at position: Position) -> Double {
        switch position {
        case .qb: return technique * 0.42 + awareness * 0.33 + power * 0.25
        case .rb, .wr, .te: return speed * 0.3 + hands * 0.3 + technique * 0.25 + awareness * 0.15
        case .ot, .og, .c, .dt: return power * 0.4 + technique * 0.4 + awareness * 0.2
        case .cb, .s: return speed * 0.35 + technique * 0.35 + awareness * 0.3
        case .lb, .edge: return power * 0.28 + speed * 0.26 + technique * 0.27 + awareness * 0.19
        case .k, .p: return power * 0.45 + technique * 0.55
        }
    }
}

public struct Tendencies: Codable, Equatable {
    public var vertical, risk, patience: Double
    var gapAttack: Double?
    public var coveredReadPreference: String {
        if patience >= 0.65 { return "Waits for the second route" }
        if patience <= 0.35 { return "Looks for an early outlet" }
        return "Mixes second reads and early outlets"
    }

    /// How often he throws into a covered read rather than checking down or throwing it away (#357). Every
    /// quarterback in the NFL challenges tight coverage sometimes; the boldest about twice as often as the most
    /// careful (NGS aggressiveness 2021-24 among 300-attempt passers: p10 11.5%, median 15%, p90 18%, max/min ~2.2).
    /// Risk shifts the share within that range instead of being the share itself.
    var coveredThrowWillingness: Double { 0.30 + 0.36 * min(1, max(0, risk)) }

    public init(vertical: Double, risk: Double, patience: Double) {
        self.vertical = vertical
        self.risk = risk
        self.patience = patience
    }
}

public struct Athlete: Identifiable, Codable, Equatable {
    public var id: Int
    public var name: String
    public var position: Position
    public var age: Int
    public var skills: Skills
    public var style: Tendencies
    var originalPocketPatience: Double?
    /// Hidden per-skill ceiling. Never shown and never read by a club's decision. Older saves have none until their next offseason.
    var ceiling: Skills?
    /// The ceiling leaves room for coaching and scheme fit (#331): only a strong situation reaches all of it.
    /// Older saves' ceilings have none and are reached as before.
    var ceilingAllowsForSituation: Bool?
    public var weeksOut: Int
    public var grade: Int { Int(skills.grade(at: position).rounded()) }

    public init(id: Int, name: String, position: Position, age: Int, skills: Skills, style: Tendencies, weeksOut: Int = 0) {
        self.id = id
        self.name = name
        self.position = position
        self.age = age
        self.skills = skills
        self.style = style
        self.weeksOut = weeksOut
    }
}

public enum Attack: String, Codable, CaseIterable {
    case quick = "Quick game", spread = "Spread vertical", protected = "Max protection", zone = "Wide zone"
    var passRate: Double {
        switch self {
        case .quick: return 0.61
        case .spread: return 0.66
        case .protected: return 0.55
        case .zone: return 0.46
        }
    }
}

public enum Coverage: String, Codable, CaseIterable {
    case press = "Pressure man", quarters = "Split safeties", disguise = "Disguised zone"
}

public struct StaffPlan: Equatable, Codable {
    var baseBlitzRate: Double { blitzRate ?? (defense == .press ? 0.54 : 0.20) }
    var baseNickelRate: Double { nickelRate ?? (defense == .quarters ? 0.76 : 0.53) }
    public var baseProtectionShare: Double { protectionShare(for: offense) }

    func protectionShare(for attack: Attack) -> Double {
        extraProtection ?? (attack == .protected ? 0.77 : 0.20)
    }

    public var offense: Attack
    public var defense: Coverage
    public var aggression: Double
    public var adaptation: Double?
    public var defensiveAdaptation: Double?
    // Set on the weekly roster from completed scrimmage assignments.
    var scrimmageLoad: [Int: Double]?
    var opponentPuntReturns: [Int: Double]?
    /// Set on the weekly roster: the staff's film read of the opponent's kickoff returners, yards per return above ordinary.
    var opponentKickReturns: [Int: Double]?
    /// Set on the weekly roster: this staff's read of the opponent's players. Game-day choices that
    /// weigh an opponent use it. A club sees its own players as they are, as does a club outside a league.
    var opponentRead: [Int: Skills]?
    /// Set on the weekly roster: this staff's film read of how much more the opponent passes in each charted situation
    /// than the league does on first down with the same personnel (OffensiveCallFilm). Nil without film.
    var opponentPassingDowns: [Int: Double]?
    /// Set on the weekly roster: this staff's film read of how often the opponent throws from two tight ends against the
    /// league's calls in the same situation (OffensiveCallFilm.heavyPersonnelRead). Nil without film.
    var opponentHeavyRead: [Int: Double]?
    /// Set on the weekly roster: each back's designed carries and yards for this club this season (#474).
    var backfieldForm: [Int: RunForm]?
    public var directionalPunts: Bool?
    /// Set on the weekly roster: the human GM set this lineup, so coaches never rest his starters for a series (#358).
    var gmLineup: Bool?
    /// The special-teams coordinator's teaching and adaptation grades, 0 to 1. Unknown counts as average.
    public var specialTeamsTeaching: Double?
    public var specialTeamsAdaptation: Double?
    public var recovery: Double?
    public var extraProtection: Double?
    public var sneakPreference: Double?
    var receiverMotionPreference: Double?
    /// The play caller's own lean toward a second back in 21 and 22 personnel (1 is ordinary). Absent from older saves.
    var backfieldLean: Double?
    var fourthDownWillingness: Double?
    /// The head coach's Adaptability, 0 to 1: how well he manages fourth downs, tries and timeouts (#489).
    /// Unknown counts as an ordinary manager.
    public var gameManagement: Double?
    /// The head coach's Evaluation, 0 to 1: his judgment on fourth downs and tries (#489). Unknown counts as ordinary.
    public var situationalJudgment: Double?
    /// The head coach's Teaching, 0 to 1: how disciplined his club is before the snap (#489). Unknown counts as ordinary.
    public var discipline: Double?
    /// How often this club draws a pre-snap flag against a typical club. NFL coaches with long tenures ran about
    /// nine flags a season apart from best to worst, on roughly 36 pre-snap flags a club, so the range is 12.5% each way.
    /// How often this club's ball carriers put the ball on the ground against a typical club. NFL coaches explain
    /// about 30% of a club's season-to-season swing in fumbles (Berry and Fowler 2021); on about 20 fumbles a club
    /// season that is a coach-to-coach spread of about 12%, or 21% each way from the best coach to the worst.
    var fumbleRate: Double {
        1 - min(0.25, max(-0.25, (discipline ?? 0.695) - 0.695)) * 0.9
    }

    var preSnapFlagRate: Double {
        1 - min(0.25, max(-0.25, (discipline ?? 0.695) - 0.695)) * 0.53
    }
    public var blitzRate: Double?
    public var nickelRate: Double?
    public var offensiveFamiliarity: Double?
    public var defensiveFamiliarity: Double?
    public var verticalReadAdjustment: Double?
    public init(offense: Attack, defense: Coverage, aggression: Double = 0.5) {
        self.offense = offense
        self.defense = defense
        self.aggression = aggression
    }
}

/// Roster order within each position is the GM's persistent depth order.
public struct GameClub: Identifiable, Codable, Equatable {
    public var id: Int
    public var name: String
    public var players: [Athlete]
    public var plan: StaffPlan
    public var kickReturnerID, puntReturnerID: Int?

    public init(id: Int, name: String, players: [Athlete], plan: StaffPlan) {
        self.id = id
        self.name = name
        self.players = players
        self.plan = plan
    }

    public func depth(at position: Position) -> [Athlete] {
        players.filter { $0.position == position }
    }

    public mutating func move(_ playerID: Int, to rank: Int) {
        guard let index = players.firstIndex(where: { $0.id == playerID }) else { return }
        let slots = players.indices.filter { players[$0].position == players[index].position }
        var ordered = slots.map { players[$0] }
        let player = ordered.remove(at: slots.firstIndex(of: index)!)
        ordered.insert(player, at: min(max(0, rank), ordered.count))
        for (slot, occupant) in zip(slots, ordered) { players[slot] = occupant }
    }
}
