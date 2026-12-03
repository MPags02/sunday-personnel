import Foundation

enum PersonnelError: Error, Equatable {
    case insufficientHealthyPlayers(Int)
}

/// Match-local snapshot. Depth order never mutates when a player rotates out.
struct AvailableRoster {
    let club: GameClub
    private(set) var healthy: [Athlete]
    private(set) var byPosition: [Position: [Athlete]]
    private(set) var rotationThresholds: [Int: Double]

    init(_ club: GameClub) throws {
        self.club = club
        healthy = club.players.filter { $0.weeksOut == 0 }
        guard healthy.count >= 11 else { throw PersonnelError.insufficientHealthyPlayers(club.id) }
        byPosition = Dictionary(grouping: healthy, by: \.position)
        rotationThresholds = Self.backfieldThresholds(byPosition[.rb] ?? [])
    }

    /// The staff's read of an opponent's player. A club sees its own players as they are.
    func read(_ player: Athlete) -> Skills { club.plan.opponentRead?[player.id] ?? player.skills }

    private static func backfieldThresholds(_ backs: [Athlete]) -> [Int: Double] {
        var limits: [Int: Double] = [:]
        for back in backs {
            guard let relief = backs.first(where: { $0.id != back.id }) else { continue }
            let advantage = Double(back.grade - relief.grade)
            limits[back.id] = min(0.95, max(0.78, 0.83 + advantage * 0.004))
        }
        return limits
    }

    private func firstAvailable(_ position: Position, excluding used: Set<Int>, wear: [Int: Double]) -> Athlete? {
        let available = (byPosition[position] ?? []).filter { !used.contains($0.id) }
        return available.first { wear[$0.id, default: 0] < rotationThresholds[$0.id, default: 0.85] }
            ?? available.min { wear[$0.id, default: 0] < wear[$1.id, default: 0] }
    }

    private func adjacentCover(for position: Position, excluding used: Set<Int>, wear: [Int: Double]) -> Athlete? {
        for neighbor in position.coverPositions {
            if let player = firstAvailable(neighbor, excluding: used, wear: wear) { return player }
        }
        return nil
    }

    private func lastResort(for position: Position, excluding used: Set<Int>) -> Athlete {
        let available = healthy.filter { !used.contains($0.id) }
        let fieldPlayers = available.filter { !$0.position.protectOnEmergencyDuty }
        // Use a specialist or quarterback on unrelated duty only if the club has exhausted its field players.
        return (fieldPlayers.isEmpty ? available : fieldPlayers).max {
            $0.skills.grade(at: position) < $1.skills.grade(at: position)
        }!
    }

    func unit(_ slots: [Position], wear: [Int: Double], wideouts: [Athlete]? = nil,
              assigned: [Int: Athlete]? = nil, reservesFirst: Bool = false) -> [Athlete] {
        var used = Set(assigned?.values.map(\.id) ?? []), result: [Athlete] = [], vacancies: [Int] = []
        var receiverIndex = 0
        // Preserve every natural-position assignment before borrowing cover for other jobs.
        for (slot, position) in slots.enumerated() {
            if let fixed = assigned?[slot] {
                result.append(fixed)
                continue
            }
            let player: Athlete?
            if reservesFirst {
                let depth = byPosition[position] ?? []
                player = depth.dropFirst(position.startingJobs(in: club.plan)).first { !used.contains($0.id) }
                    ?? depth.first { !used.contains($0.id) }
            } else if position == .wr, let wideouts, receiverIndex < wideouts.count {
                player = wideouts[receiverIndex]
                receiverIndex += 1
            } else {
                player = firstAvailable(position, excluding: used, wear: wear)
            }
            if let player {
                result.append(player)
                used.insert(player.id)
            } else {
                vacancies.append(result.count)
                result.append(healthy[0])
            }
        }
        var unfilled: [Int] = []
        for slot in vacancies {
            if let player = adjacentCover(for: slots[slot], excluding: used, wear: wear) {
                result[slot] = player
                used.insert(player.id)
            } else {
                unfilled.append(slot)
            }
        }
        for slot in unfilled {
            let player = lastResort(for: slots[slot], excluding: used)
            result[slot] = player
            used.insert(player.id)
        }
        return result
    }

    func backToStartSeries(wear: [Int: Double], work: [Int: BackfieldWorkload], draw: Double) -> Int? {
        guard let backs=byPosition[.rb], let lead=backs.first else { return nil }
        guard let relief=backs.dropFirst().first, work[lead.id] != nil || work[relief.id] != nil else { return lead.id }
        let difference=Double(lead.grade-relief.grade)
        let fatigue=wear[lead.id,default:0]-wear[relief.id,default:0]
        let reliefShare=min(0.55,max(0.025,0.24-0.016*difference+0.24*fatigue))
        return draw < reliefShare ? relief.id : lead.id
    }

    func offensiveUnit(twoEnds: Bool, wear: [Int: Double], quarterback: Athlete? = nil, continuingBack: Int? = nil,
                       sustainedWork: Double = 0) -> [Athlete] {
        let slots = ScrimmagePersonnel(twoTightEnds: twoEnds, nickel: false).offenseSlots
        var assigned = quarterback.map { [0: $0] } ?? [:]
        if let continuingBack, let backs = byPosition[.rb],
           let runner = backs.first(where: { $0.id == continuingBack }),
           let alternate = backs.first(where: { $0.id != continuingBack }) {
            // Re-evaluate a back between drives. Within his series the staff can leave him
            // on the field through several touches if his conditioning and relief warrant it.
            let endurance = min(1, max(0, (runner.skills.stamina - 40) / 55))
            let jobGap = min(0.38, max(-0.20, Double(runner.grade - alternate.grade) * 0.012))
            let limit = 0.86 + 0.25 * endurance + jobGap + 0.80 * sustainedWork
            if wear[continuingBack, default: 0] < limit {
                assigned[1] = runner
            }
        }
        return unit(slots, wear: wear, wideouts: receivers(for: twoEnds ? 2 : 3, wear: wear),
                    assigned: assigned)
    }

    func defensiveUnit(personnel: ScrimmagePersonnel, against offense: [Athlete], wear: [Int: Double]) -> [Athlete] {
        var defense = unit(personnel.defenseSlots, wear: wear)
        guard personnel.nickel else { return defense }
        // The depth chart supplies the same two outside corners as the base defense.
        // Move a starter inside when his gain there outweighs the cost on his boundary.
        let boundary = [defense[6], defense[7]], addition = defense[8]
        defense[6] = addition
        defense[7] = boundary[0]
        defense[8] = boundary[1]
        guard addition.position == .cb else { return defense }
        func outside(_ player: Athlete) -> Double {
            let skills = player.skills
            return skills.speed * 0.48 + skills.technique * 0.36 + skills.awareness * 0.16
        }
        func inside(_ player: Athlete) -> Double {
            let skills = player.skills
            return skills.awareness * 0.40 + skills.technique * 0.32 + skills.power * 0.18 + skills.speed * 0.10
        }
        func receiving(_ player: Athlete) -> Double {
            let skills = read(player)
            return skills.technique * 0.45 + skills.hands * 0.30 + skills.speed * 0.25
        }
        let underneath = max(receiving(offense[9]), receiving(offense[10]))
        var bestExchange = 5 + 3 * (1 - (club.plan.defensiveAdaptation ?? 0.5))
        var exchange: Int?
        for index in boundary.indices where boundary[index].position == .cb {
            let starter = boundary[index]
            let insideWeight = min(1.25, max(0.70, 0.90 + (underneath - receiving(offense[7 + index])) * 0.015))
            let improvement = (inside(starter) - inside(addition)) * insideWeight - (outside(starter) - outside(addition))
            if improvement > bestExchange {
                bestExchange = improvement
                exchange = index
            }
        }
        if let exchange { defense.swapAt(6, 7 + exchange) }
        return defense
    }

    /// A coverage edge this large keeps the linebacker on every dime call.
    static let linebackerEdgeForCertainty = 20.0

    /// The fifth coverage player keeps his slot or boundary assignment. The next
    /// available safety or corner competes for the weak-side linebacker's job.
    /// A linebacker who covers better keeps the job on a share of calls that grows with his edge.
    /// A draw of 0 keeps him whenever he is better, as before this was graded.
    func dimeBack(behind nickel: [Athlete], against offense: [Athlete], wear: [Int: Double],
                  draw: Double = 0) -> Athlete? {
        guard nickel[5].position == .lb,
              nickel[6...10].allSatisfy({ $0.position == .s || $0.position == .cb }) else { return nil }
        let onField = Set(nickel.map(\.id))
        let fourthCorner = firstAvailable(.cb, excluding: onField, wear: wear)
        let thirdSafety = firstAvailable(.s, excluding: onField, wear: wear)
        let inside = offense[9]
        func assignment(_ player: Athlete) -> Double {
            let skills = player.skills
            let physical = inside.position == .te ? 0.19 : 0.09
            let range = club.plan.defense == .quarters ? 0.31 : 0.24
            return physical * skills.power + range * skills.speed + 0.28 * skills.technique
                + (1 - physical - range - 0.28) * skills.awareness - 9 * wear[player.id, default: 0]
        }
        guard let best = [thirdSafety, fourthCorner].compactMap({ $0 }).max(by: { assignment($0) < assignment($1) })
        else { return nil }
        let willingness = 3 + 7 * (club.plan.defensiveAdaptation ?? 0.5)
        let edge = assignment(nickel[5]) - assignment(best) - willingness
        return edge <= 0 || draw >= edge / Self.linebackerEdgeForCertainty ? best : nil
    }

    /// On a passing down an end may play over a guard. Compare the complete pair
    /// so moving an excellent outside rusher inside also costs his outside matchup.
    func passRushFront(_ defense: inout [Athlete], wear: [Int: Double]) -> InteriorEdgeSide? {
        guard defense[0].position == .edge, defense[3].position == .edge,
              defense[1].position == .dt, defense[2].position == .dt,
              let reserve = firstAvailable(.edge, excluding: Set(defense.map(\.id)), wear: wear) else { return nil }

        func value(_ inside: Athlete, _ outside: Athlete) -> Double {
            // A lighter inside front still has to handle a draw or a change of call.
            let anchor = 0.65 * inside.skills.power + 0.35 * inside.skills.technique
            let fatigue = 7 * (wear[inside.id, default: 0] + wear[outside.id, default: 0])
            return 0.78 * inside.skills.interiorRush + 0.22 * anchor + outside.skills.edgeRush - fatigue
        }

        var bestGain = 2.5 - 2 * (club.plan.defensiveAdaptation ?? 0.5)
        var best: (side: InteriorEdgeSide, inside: Athlete, outside: Athlete)?
        for side in InteriorEdgeSide.allCases {
            let tackle = defense[side.inside], end = defense[side.outside]
            let original = value(tackle, end)
            for pair in [(inside: end, outside: reserve), (inside: reserve, outside: end)] {
                let gain = value(pair.inside, pair.outside) - original
                if gain > bestGain {
                    bestGain = gain
                    best = (side, pair.inside, pair.outside)
                }
            }
        }
        guard let best else { return nil }
        defense[best.side.inside] = best.inside
        defense[best.side.outside] = best.outside
        return best.side
    }

    func specialist(_ position: Position) -> Athlete {
        byPosition[position]?.first ?? adjacentCover(for: position, excluding: [], wear: [:])
            ?? lastResort(for: position, excluding: [])
    }

    mutating func withdraw(_ player: Athlete) -> Bool {
        guard healthy.count > 11 else { return false }
        healthy.removeAll { $0.id == player.id }
        byPosition[player.position]?.removeAll { $0.id == player.id }
        if player.position == .rb { rotationThresholds = Self.backfieldThresholds(byPosition[.rb] ?? []) }
        return true
    }
}

extension Position {
    // These are emergency neighbors, after all available players at the requested position.
    fileprivate var coverPositions: [Position] {
        switch self {
        case .c: return [.og, .ot]
        case .og: return [.c, .ot]
        case .ot: return [.og, .c, .te]
        case .qb: return [.wr, .rb, .te]
        case .rb: return [.wr, .te]
        case .wr: return [.te, .rb, .cb]
        case .te: return [.wr, .ot, .rb]
        case .edge: return [.lb, .dt]
        case .dt: return [.edge, .lb]
        case .lb: return [.s, .edge]
        case .cb: return [.s, .wr]
        case .s: return [.cb, .lb]
        case .k: return [.p]
        case .p: return [.k]
        }
    }

    var protectOnEmergencyDuty: Bool { self == .qb || self == .k || self == .p }
}

extension Skills {
    var edgeRush: Double { technique * 0.53 + speed * 0.47 }
    var interiorRush: Double { power * 0.48 + technique * 0.42 + speed * 0.10 }

    // OL movement is on the common skill scale; their typical movement is below their anchor.
    static let lineMovementOffset = 15.0
    static let edgePhysicalShare = 0.35

    static func mirrorShare(width: Double, speedAdvantage: Double) -> Double {
        let speedThreat = min(1, max(0, 0.5 + speedAdvantage / 40))
        return edgePhysicalShare * min(1, max(0, width)) * speedThreat
    }

    func edgeProtection(width: Double = 0.5, speedAdvantage: Double = 0) -> Double {
        // A wide speed rush tests the kick slide and ability to keep the outside shoulder.
        // The closer the defender plays to the blocker's chest, the more a firm anchor matters.
        let mirror = Self.mirrorShare(width: width, speedAdvantage: speedAdvantage)
        return 0.65 * technique + (Self.edgePhysicalShare - mirror) * power + mirror * (speed + Self.lineMovementOffset)
    }

    static let interiorAnchorShare = 0.38

    func interiorProtection(alongside partner: Skills) -> Double {
        power * Self.interiorAnchorShare + technique * 0.36 + awareness * 0.16 + partner.awareness * 0.10
    }
}

public struct ProtectionDuel {
    public let lane: RushLane
    public let blocker, rusher: Athlete
    let protection, rush: Double
    var advantage: Double { rush - protection }
}

extension StaffPlan {
    func nickelRate(against offense: [Athlete], quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int, spot: Int) -> Double {
        // A long down starts at seven yards, as in the dime choice (#252).
        let longPassingDown = down >= 2 && distance >= 7
        let latePassingDrive = (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0
        // Only the goal line compresses the field. A short distance elsewhere still leaves the whole field to cover (#252).
        let goalLine = spot >= 95
        let eligibles = offense.suffix(4)
        let twoTightEnds = eligibles.filter({ $0.position == .te }).count >= 2
        // On a long down the staff weighs the opponent's film: an offense that throws there more than the league
        // throws on first down draws more of the sub package, one that keeps running draws less (#259).
        let tendency = longPassingDown ? opponentPassingDowns?[OffensiveCallFilm.situation(down: down, distance: distance,
                                                                                         twoTightEnds: twoTightEnds)] ?? 1 : 1
        let passingBump = max(latePassingDrive ? 0.15 : 0, longPassingDown ? 0.15 * tendency : 0)
        let base = min(0.98, baseNickelRate + passingBump)
        let adjust = defensiveAdaptation ?? 0.5
        // A compressed field gives the third linebacker a role even when the slot stays out.
        let matchWide = (0.68 + 0.26 * adjust) * (goalLine ? 0.65 : 1)
        let matchHeavy = 0.79 - 0.15 * adjust
        if twoTightEnds {
            // On third or fourth down with three or more to go, both tight ends are mainly receiving threats (#235, #252).
            // The coach moves toward his answer to three receivers, and the heavier personnel keeps part of the
            // base unit on the field. On other downs he matches the run threat of the personnel, and the
            // down and distance still add their passing threat on top of that match.
            if down >= 3 && distance >= 3 { return base + (1 - base) * matchWide * matchHeavy }
            // How far he matches the heavier personnel follows how often this offense throws from it in this
            // situation, against the league's calls there with any personnel (#262).
            let heavyRead = goalLine ? 1 : opponentHeavyRead?[OffensiveCallFilm.situation(down: down, distance: distance,
                                                                                         twoTightEnds: true)] ?? 1
            return min(0.98, baseNickelRate * (goalLine ? matchHeavy * 0.8 : matchHeavy) * heavyRead + passingBump)
        }
        if eligibles.filter({ $0.position == .wr }).count >= 3 {
            return base + (1 - base) * matchWide
        }
        return base
    }
}

/// A dime back plays the second inside coverage assignment in a four-man front.
enum DefensivePackage {
    case base, nickel, dime
}

extension StaffPlan {
    func package(against offense: [Athlete], quarter: Int, seconds: Int, margin: Int,
                 down: Int, distance: Int, spot: Int, draw: Double) -> DefensivePackage {
        let subRate = nickelRate(against: offense, quarter: quarter, seconds: seconds, margin: margin,
                                 down: down, distance: distance, spot: spot)
        guard draw < subRate else { return .base }
        let wide = offense.suffix(4).filter { $0.position == .wr }.count >= 3
        let passingDown = down >= 3 && distance >= 4
        let dimeRate: Double
        if passingDown {
            dimeRate = distance >= 7 ? (wide ? 0.43 : 0.36) : (wide ? 0.30 : 0.21)
        } else {
            dimeRate = wide ? 0.08 : 0.018
        }
        let spread = 0.48 + 0.85 * baseNickelRate
        let latePass = (quarter == 2 || quarter >= 4) && seconds <= 100 && margin <= 0 && distance >= 4
        let field = spot >= 95 || distance <= 2 ? 0.42 : 1.0
        return draw < (dimeRate * spread + (latePass ? 0.07 : 0)) * field ? .dime : .nickel
    }
}

enum InteriorEdgeSide: String, Codable, CaseIterable {
    case offensiveLeft, offensiveRight

    var inside: Int { self == .offensiveLeft ? 2 : 1 }
    var outside: Int { self == .offensiveLeft ? 3 : 0 }
}

/// The sixth back's position is absent from older gamebooks.
struct ScrimmagePersonnel: Codable, Equatable {
    let twoTightEnds, nickel: Bool
    var dimeBack: Position?
    var insideEdge: InteriorEdgeSide?
    var emergencyPlayers: [Int]?
    var underCenter: Bool?

    private static let offenseBase: [Position] = [.qb,.rb,.ot,.og,.c,.og,.ot,.wr,.wr,.te]
    private static let twoEndOffense = offenseBase + [.te]
    private static let threeWideOffense = offenseBase + [.wr]
    private static let baseDefense: [Position] = [.edge,.dt,.dt,.edge,.lb,.lb,.lb,.cb,.cb,.s,.s]
    private static let nickelDefense: [Position] = [.edge,.dt,.dt,.edge,.lb,.lb,.cb,.cb,.cb,.s,.s]

    var offenseSlots: [Position] { twoTightEnds ? Self.twoEndOffense : Self.threeWideOffense }
    var defenseSlots: [Position] {
        guard nickel else { return Self.baseDefense }
        guard let dimeBack else { return Self.nickelDefense }
        var slots = Self.nickelDefense
        slots[5] = dimeBack
        if let insideEdge { slots[insideEdge.inside] = .edge }
        return slots
    }

    func coverSlot(forReceiver slot: Int) -> Int {
        if slot == 9 && dimeBack != nil { return 5 }
        return slot >= 9 ? 6 : slot
    }

    mutating func recordEmergencyPlayers(offense: [Athlete], defense: [Athlete]) {
        var ids: [Int] = []
        for (slot, athlete) in zip(offenseSlots, offense) where athlete.position != slot { ids.append(athlete.id) }
        for (slot, athlete) in zip(defenseSlots, defense) where athlete.position != slot { ids.append(athlete.id) }
        if !ids.isEmpty { emergencyPlayers = ids }
    }
}

extension PlayEvent {
    func assignments(onOffense: Bool) -> Zip2Sequence<[Position], [Int]>? {
        guard let personnel else { return nil }
        let players = onOffense ? offensiveUnit : defensiveUnit
        let slots = onOffense ? personnel.offenseSlots : personnel.defenseSlots
        guard slots.count == players.count else { return nil }
        return zip(slots, players)
    }
}

struct Formation {
    let personnel: ScrimmagePersonnel
    let offense, defense: [Athlete]
    let passer, back, edge, tackle: Athlete
    private(set) var target, corner: Athlete
    private let receiverDraw: Double
    /// The offensive staff's read of the opponent's players, from the weekly plan.
    private let attackerRead: [Int: Skills]?
    private(set) var backReadAlignment: BackReadAlignment?
    let protection, rush, pursuit: Double
    let wideZoneBlock, downhillBlock: Double
    var runConcept: HandoffConcept
    var runBlock: Double { runConcept == .wideZone ? wideZoneBlock : downhillBlock }

    static func passProtection(tackleTechnique: Double, tacklePower: Double, interior: Double) -> Double {
        tackleTechnique * 0.47 + tacklePower * 0.25 + interior * 0.28
    }

    /// The offense's staff read of an opposing player. A club outside a league sees him as he is.
    func offenseRead(_ player: Athlete) -> Skills { attackerRead?[player.id] ?? player.skills }

    var edgeMatchup: ProtectionDuel { edgeMatchup(rusherSkills: edge.skills) }

    /// The edge matchup as the offensive staff sees it on film before the game.
    var plannedEdgeMatchup: ProtectionDuel { edgeMatchup(rusherSkills: offenseRead(edge)) }

    private func edgeMatchup(rusherSkills rush: Skills) -> ProtectionDuel {
        ProtectionDuel(lane: .edge, blocker: tackle, rusher: edge,
                       protection: tackle.skills.edgeProtection(width: edge.style.vertical,
                                                                 speedAdvantage: rush.speed - rush.power),
                       rush: rush.edgeRush)
    }

    func interiorMatchup(overCenter: Bool) -> ProtectionDuel { interiorMatchup(overCenter: overCenter, planned: false) }

    /// The interior matchup as the offensive staff sees it on film before the game.
    func plannedInteriorMatchup(overCenter: Bool) -> ProtectionDuel { interiorMatchup(overCenter: overCenter, planned: true) }

    private func interiorMatchup(overCenter: Bool, planned: Bool) -> ProtectionDuel {
        let left = tackle.id == offense[2].id
        let guardPlayer = offense[left ? 3 : 5], center = offense[4]
        let blocker = overCenter ? center : guardPlayer
        let partner = overCenter ? guardPlayer : center
        let rusher = defense[left ? 2 : 1]
        let protection = blocker.skills.interiorProtection(alongside: partner.skills)
        let rush = (planned ? offenseRead(rusher) : rusher.skills).interiorRush
        return ProtectionDuel(lane: .interior, blocker: blocker, rusher: rusher, protection: protection, rush: rush)
    }

    func coverageDuties(shell: Coverage, safetyDown: Bool, draw: inout RandomSource) -> CoverageDuties {
        let left = offense[7].id == target.id || offense[9].id == target.id
        let near = defense[left ? 9 : 10]
        // The box safety has already committed. The other safety can still take the deep handoff.
        let middle = safetyDown ? defense[10] : near
        let inside = target.id == back.id || target.id == offense[9].id || target.id == offense[10].id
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
        let weak = defense[left ? 4 : 5]
        let other = weak.id == short.id || weak.id == deep.id ? defense[left ? 5 : 4] : weak
        let outlet = underneathSafety.id != short.id && draw.unit() < safetyShare ? underneathSafety : other
        return CoverageDuties(short: short, deep: deep, outlet: outlet)
    }

    func secondaryReceiver(keptIn: Bool, draw: Double, reserved: Int? = nil) -> Athlete {
        let eligible = offense.suffix(2).filter { $0.position == .te && $0.id != target.id && $0.id != reserved }
        func fit(_ p: Athlete) -> Double {
            if keptIn { return p.passProtectionHelp }
            return p.skills.hands * 0.5 + p.skills.awareness * 0.3 + p.skills.speed * 0.2
        }
        let end = eligible.max(by: { fit($0) < fit($1) })
        if back.id == target.id { return end ?? (offense[9].id == reserved ? offense[10] : offense[9]) }
        guard let end else { return back }
        let heavy = offense[10].position == .te
        let share = (keptIn ? 0.46 : 0.29) + (heavy ? 0.20 : 0) + (fit(end) - fit(back)) * 0.012
        return draw < min(0.90, max(0.08, share)) ? end : back
    }

    /// The coordinator chooses the progression before seeing the coverage rotation.
    /// Only receivers already in the formation can be the first read.
    /// With the clock to stop, the coordinator leans on the two outside receivers, whose routes break toward the sideline.
    mutating func callFirstRoute(for attack: Attack, sideline: Bool = false) {
        let speedWeight: Double
        switch attack {
        case .protected: speedWeight = 0.42
        case .spread: speedWeight = 0.34
        case .zone: speedWeight = 0.26
        case .quick: speedWeight = 0.17
        }
        let alignments = Self.routeAlignments.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        // The original call specifies a detached route or a release from the line.
        // The depth chart also supplies the assigned alignment for an emergency replacement.
        guard let originalSlot = offense.firstIndex(where: { $0.id == target.id }) else { return }
        let attached = personnel.offenseSlots[originalSlot] == .te
        var previous = 0.0, ticket = 0.0, share = 0.0
        var choices = [(slot: Int, weight: Double)]()
        for (slot, frequency) in alignments {
            let start = previous
            previous += frequency
            guard (personnel.offenseSlots[slot] == .te) == attached else { continue }
            ticket += max(0, min(frequency, receiverDraw - start))
            share += frequency
            choices += routeChoices(slots: [slot], speedWeight: speedWeight, sideline: sideline)
        }
        var point = ticket / share
        if attached, let roles = tightEndRoles {
            // A blocking end releases late on most concepts. When the read fell to his release, the
            // coordinator built the concept around the other routes instead, weighed the same way.
            let inline = roles.inline, frequency = alignments.first { $0.0 == inline }!.1
            let otherEnd = choices.first { $0.slot != inline }!
            let kept = (share - frequency * (1 - roles.release)) / share
            if point < kept {
                point /= kept
                choices = choices.map { $0.slot == inline ? ($0.slot, $0.weight * roles.release) : $0 }
            } else {
                point = (point - kept) / (1 - kept)
                choices = [otherEnd] + routeChoices(slots: [7, 8], speedWeight: speedWeight, sideline: sideline)
            }
        }
        guard choices.count > 1 else { return }
        point *= choices.reduce(0) { $0 + $1.weight }
        for (slot, weight) in choices {
            point -= weight
            if point <= 0 || slot == choices.last?.slot {
                target = offense[slot]
                corner = defense[personnel.coverSlot(forReceiver: slot)]
                return
            }
        }
    }

    private static let routeAlignments = [7: 0.31, 8: 0.25, 9: 0.20, 10: 0.24]

    /// Each route weighed by its alignment frequency and the receiver against his marker.
    private func routeChoices(slots: [Int], speedWeight: Double, sideline: Bool) -> [(slot: Int, weight: Double)] {
        slots.map { slot in
            let frequency = Self.routeAlignments[slot]!
            // The coordinator weighs the opposing marker through his staff's film read.
            let marker = offenseRead(defense[personnel.coverSlot(forReceiver: slot)])
            let receiver = offense[slot]
            let route = receiver.skills.hands * 0.28 + receiver.skills.speed * speedWeight
                + receiver.skills.technique * (0.72 - speedWeight)
            let coverage = marker.speed * speedWeight + marker.awareness * 0.28
                + marker.technique * (0.72 - speedWeight)
            let boundary = sideline && (slot == 7 || slot == 8) ? 1.7 : 1.0
            return (slot, boundary * frequency * exp(min(1.1, max(-1.1, (route - coverage) / 21))))
        }
    }

    /// With two tight ends on the field, the coordinator gives the receiving routes to the end who suits the
    /// receiving tight end's job better, relative to the in-line blocker's job, than his partner does.
    /// The other end stays attached and releases late, as a flat, a delay or a leak, on a share of concepts
    /// that falls as the pair's jobs grow apart. A matched pair both run full routes.
    /// The club judges its own ends by their true ratings.
    var tightEndRoles: (inline: Int, release: Double)? {
        guard personnel.offenseSlots[9] == .te, personnel.offenseSlots[10] == .te,
              offense[9].position == .te, offense[10].position == .te else { return nil }
        let jobs = PlayerRole.options(at: .te)
        func edge(_ end: Athlete) -> Double { jobs[1].execution(on: end) - jobs[0].execution(on: end) }
        let inline = edge(offense[9]) < edge(offense[10]) ? 9 : 10
        // In rating points. A full rating tier (ten points, a median starter to a Pro Bowl level) between
        // the two ends' job fits makes them clear specialists.
        let split = edge(offense[19 - inline]) - edge(offense[inline])
        return (inline, 1 - 0.75 * min(1, split / 10))
    }

    mutating func callBackfieldRoute(for attack: Attack, draw: inout RandomSource) {
        let base: Double, slotShare: Double
        switch attack {
        case .quick: (base, slotShare) = (0.18, 0.33)
        case .zone: (base, slotShare) = (0.14, 0.15)
        case .spread: (base, slotShare) = (0.10, 0.62)
        case .protected: (base, slotShare) = (0.055, 0.12)
        }
        func receiving(_ player: Athlete) -> Double {
            player.skills.hands * 0.50 + player.skills.technique * 0.30 + player.skills.speed * 0.20
        }
        let fit = max(0.4, min(1.8, 1 + (receiving(back) - receiving(target)) / 37))
        guard draw.unit() < base * fit else { return }
        // A flexed back draws the defense's slot assignment, a nickel back or a base linebacker.
        backReadAlignment = draw.unit() < slotShare ? .slot : .backfield
        target = back
        corner = defense[backReadAlignment == .slot ? 6 : 4]
    }

    init(attackers: AvailableRoster, defenders: AvailableRoster, nickel: Bool, heavy: Bool,
         targetDraw: Double, leftEdge: Bool, offensiveWear: [Int: Double], defensiveWear: [Int: Double],
         selectedOffense: [Athlete]? = nil, requestDime: Bool = false, passingFront: Bool = false,
         dimeDraw: Double = 0) {
        var personnel = ScrimmagePersonnel(twoTightEnds: heavy, nickel: nickel)
        let offense = selectedOffense ?? attackers.offensiveUnit(twoEnds: heavy, wear: offensiveWear)
        var defense = defenders.defensiveUnit(personnel: personnel, against: offense, wear: defensiveWear)
        if requestDime && nickel, let sixth = defenders.dimeBack(behind: defense, against: offense, wear: defensiveWear,
                                                                       draw: dimeDraw) {
            defense[5] = sixth
            personnel.dimeBack = sixth.position
            if passingFront { personnel.insideEdge = defenders.passRushFront(&defense, wear: defensiveWear) }
        }
        personnel.recordEmergencyPlayers(offense: offense, defense: defense)
        self.personnel = personnel
        self.offense = offense
        self.defense = defense
        receiverDraw = targetDraw
        attackerRead = attackers.club.plan.opponentRead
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
        corner = defense[personnel.coverSlot(forReceiver: receiverIndex)]
        self.tackle = offense[leftEdge ? 2 : 6]
        let tackle = self.tackle.skills
        let interior = (offense[3].skills.power + offense[4].skills.awareness + offense[5].skills.power) / 3
        protection = Self.passProtection(tackleTechnique: tackle.technique, tacklePower: tackle.power, interior: interior)
        let insideRush = (defense[1].skills.power + defense[2].skills.technique) / 2
        rush = edge.skills.technique * 0.38 + edge.skills.speed * 0.34 + insideRush * 0.28
        let playsideGuard = offense[leftEdge ? 3 : 5]
        wideZoneBlock = (playsideGuard.skills.speed + tackle.technique + interior) / 3
        downhillBlock = (tackle.power + interior * 2) / 3
        runConcept = attackers.club.plan.offense == .zone ? .wideZone : .downhill
        pursuit = (insideRush + defense[4].skills.awareness + defense[5].skills.speed) / 3
    }
}
