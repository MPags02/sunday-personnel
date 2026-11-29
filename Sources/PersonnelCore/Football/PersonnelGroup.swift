import Foundation

enum PersonnelError: Error, Equatable {
    case insufficientHealthyPlayers(Int)
}

/// Match-local snapshot. Depth order never mutates when a player rotates out.
struct AvailableRoster {
    let club: GameClub
    private(set) var healthy: [Athlete]
    private(set) var byPosition: [Position: [Athlete]]
    private var rotationThresholds: [Int: Double]

    init(_ club: GameClub) throws {
        self.club = club
        healthy = club.players.filter { $0.weeksOut == 0 }
        guard healthy.count >= 11 else { throw PersonnelError.insufficientHealthyPlayers(club.id) }
        byPosition = Dictionary(grouping: healthy, by: \.position)
        rotationThresholds = Self.backfieldThresholds(byPosition[.rb] ?? [])
    }

    private static func backfieldThresholds(_ backs: [Athlete]) -> [Int: Double] {
        var limits: [Int: Double] = [:]
        for back in backs {
            guard let relief = backs.first(where: { $0.id != back.id }) else { continue }
            let advantage = Double(back.grade - relief.grade)
            limits[back.id] = min(0.95, max(0.78, 0.83 + advantage * 0.004))
        }
        return limits
    }

    func unit(_ slots: [Position], wear: [Int: Double]) -> [Athlete] {
        var used = Set<Int>()
        var result: [Athlete] = []
        // Reserve natural-position starters before filling vacancies out of position.
        var vacancies: [Int] = []
        for position in slots {
            let group = byPosition[position] ?? []
            let available = group.filter { !used.contains($0.id) }
            if let player = available.first(where: { wear[$0.id, default: 0] < rotationThresholds[$0.id, default: 0.85] }) ??
                available.min(by: { wear[$0.id, default: 0] < wear[$1.id, default: 0] }) {
                result.append(player)
                used.insert(player.id)
            } else {
                vacancies.append(result.count)
                result.append(healthy[0])
            }
        }
        for slot in vacancies {
            let emergency = healthy.first { !used.contains($0.id) }!
            result[slot] = emergency
            used.insert(emergency.id)
        }
        return result
    }

    func specialist(_ position: Position) -> Athlete {
        byPosition[position]?.first ?? healthy.max { $0.skills.power < $1.skills.power }!
    }

    func kickingUnit(with specialist: Athlete) -> [Athlete] {
        // Reserve receivers and defensive backs earn game-day work as gunners and blockers.
        var unit = [specialist]
        let order: [Position] = [.c,.lb,.cb,.wr,.s,.te,.rb,.edge,.og,.dt,.ot]
        for position in order {
            let group = byPosition[position] ?? []
            let jobs = position.startingJobs(in: club.plan)
            let reserves = Array(group.dropFirst(jobs)) + Array(group.prefix(jobs))
            for player in reserves.prefix(position == .lb || position == .cb ? 2 : 1)
            where unit.count < 11 && !unit.contains(where: { $0.id == player.id }) {
                unit.append(player)
            }
        }
        for player in healthy where unit.count < 11 && !unit.contains(where: { $0.id == player.id }) { unit.append(player) }
        return unit
    }

    mutating func withdraw(_ player: Athlete) -> Bool {
        guard healthy.count > 11 else { return false }
        healthy.removeAll { $0.id == player.id }
        byPosition[player.position]?.removeAll { $0.id == player.id }
        if player.position == .rb { rotationThresholds = Self.backfieldThresholds(byPosition[.rb] ?? []) }
        return true
    }
}

extension Skills {
    var edgeProtection: Double { technique * 0.65 + power * 0.35 }

    func interiorProtection(alongside partner: Skills) -> Double {
        power * 0.38 + technique * 0.36 + awareness * 0.16 + partner.awareness * 0.10
    }
}

public struct ProtectionDuel {
    public let lane: RushLane
    public let blocker, rusher: Athlete
    let protection, rush: Double
    var advantage: Double { rush - protection }
}

struct Formation {
    let offense, defense: [Athlete]
    let passer, back, target, edge, corner, tackle: Athlete
    let protection, rush, runBlock, pursuit: Double

    static func passProtection(tackleTechnique: Double, tacklePower: Double, interior: Double) -> Double {
        tackleTechnique * 0.47 + tacklePower * 0.25 + interior * 0.28
    }

    var edgeMatchup: ProtectionDuel {
        ProtectionDuel(lane: .edge, blocker: tackle, rusher: edge,
                       protection: tackle.skills.edgeProtection,
                       rush: edge.skills.technique * 0.53 + edge.skills.speed * 0.47)
    }

    func interiorMatchup(overCenter: Bool) -> ProtectionDuel {
        let left = tackle.id == offense[2].id
        let guardPlayer = offense[left ? 3 : 5], center = offense[4]
        let blocker = overCenter ? center : guardPlayer
        let partner = overCenter ? guardPlayer : center
        let rusher = defense[left ? 2 : 1]
        let protection = blocker.skills.interiorProtection(alongside: partner.skills)
        let rush = rusher.skills.power * 0.48 + rusher.skills.technique * 0.42 + rusher.skills.speed * 0.10
        return ProtectionDuel(lane: .interior, blocker: blocker, rusher: rusher, protection: protection, rush: rush)
    }

    func coverageDuties(shell: Coverage, safetyDown: Bool, draw: inout RandomSource) -> CoverageDuties {
        let left = offense[7].id == target.id || offense[9].id == target.id
        let near = defense[left ? 9 : 10]
        // The box safety has already committed. The other safety can still take the deep handoff.
        let middle = safetyDown ? defense[10] : near
        let inside = target.id == offense[9].id || target.id == offense[10].id
        let deepShare: Double
        switch shell {
        case .quarters: deepShare = inside ? 0.77 : 0.48
        case .disguise: deepShare = inside ? 0.58 : 0.34
        case .press: deepShare = inside ? 0.29 : 0.14
        }
        let deep = draw.unit() < deepShare * (safetyDown ? 0.55 : 1) ? middle : corner
        let shortRotation = inside && shell == .disguise && draw.unit() < (safetyDown ? 0.32 : 0.21)
        let short = shortRotation ? defense[9] : corner
        let underneathSafety = middle.id == defense[9].id ? defense[10] : defense[9]
        let safetyShare = shell == .disguise ? 0.45 : shell == .quarters ? 0.20 : 0.13
        let outlet = underneathSafety.id != short.id && draw.unit() < safetyShare ? underneathSafety : defense[left ? 4 : 5]
        return CoverageDuties(short: short, deep: deep, outlet: outlet)
    }

    func progressionRoute(for attack: Attack, draw: inout RandomSource) -> SecondRoute {
        // The other outside route has a separate defender and stays available when the outlet chips.
        let side: Int
        switch target.id {
        case offense[7].id: side = 8
        case offense[8].id: side = 7
        default: side = draw.unit() < 0.5 ? 7 : 8
        }
        let vertical: Double
        switch attack {
        case .spread: vertical = 0.71
        case .protected: vertical = 0.63
        case .quick: vertical = 0.24
        case .zone: vertical = 0.38
        }
        return SecondRoute(receiver: offense[side], defender: defense[side], deep: draw.unit() < vertical)
    }

    func secondaryReceiver(keptIn: Bool, draw: Double) -> Athlete {
        let eligible = offense.suffix(2).filter { $0.position == .te && $0.id != target.id }
        func fit(_ p: Athlete) -> Double {
            if keptIn { return p.passProtectionHelp }
            return p.skills.hands * 0.5 + p.skills.awareness * 0.3 + p.skills.speed * 0.2
        }
        guard let end = eligible.max(by: { fit($0) < fit($1) }) else { return back }
        let heavy = offense[10].position == .te
        let share = (keptIn ? 0.46 : 0.29) + (heavy ? 0.20 : 0) + (fit(end) - fit(back)) * 0.012
        return draw < min(0.90, max(0.08, share)) ? end : back
    }

    init(attackers: AvailableRoster, defenders: AvailableRoster, nickel: Bool, heavy: Bool,
         targetDraw: Double, leftEdge: Bool, offensiveWear: [Int: Double], defensiveWear: [Int: Double]) {
        let extra: Position = heavy ? .te : .wr
        let offense = attackers.unit([.qb,.rb,.ot,.og,.c,.og,.ot,.wr,.wr,.te,extra], wear: offensiveWear)
        let defense = defenders.unit([.edge,.dt,.dt,.edge,.lb,.lb,nickel ? .cb : .lb,.cb,.cb,.s,.s], wear: defensiveWear)
        self.offense = offense
        self.defense = defense
        passer = offense[0]
        back = offense[1]
        let outside = targetDraw < 0.31 ? 7 : 8
        let receiverIndex: Int
        switch targetDraw {
        case 0..<0.56: receiverIndex = outside
        case 0.56..<0.76: receiverIndex = 9
        default: receiverIndex = 10
        }
        target = offense[receiverIndex]
        edge = defense[leftEdge ? 3 : 0]
        corner = defense[receiverIndex >= 9 ? 6 : outside]
        self.tackle = offense[leftEdge ? 2 : 6]
        let tackle = self.tackle.skills
        let interior = (offense[3].skills.power + offense[4].skills.awareness + offense[5].skills.power) / 3
        protection = Self.passProtection(tackleTechnique: tackle.technique, tacklePower: tackle.power, interior: interior)
        let insideRush = (defense[1].skills.power + defense[2].skills.technique) / 2
        rush = edge.skills.technique * 0.38 + edge.skills.speed * 0.34 + insideRush * 0.28
        let zone = attackers.club.plan.offense == .zone
        runBlock = zone ? (offense[3].skills.speed + tackle.technique + interior) / 3 : (tackle.power + interior * 2) / 3
        pursuit = (insideRush + defense[4].skills.awareness + defense[5].skills.speed) / 3
    }
}
