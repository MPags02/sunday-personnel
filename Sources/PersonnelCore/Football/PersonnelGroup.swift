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
              assigned: [Int: Athlete]? = nil, reservesFirst: Bool = false, resting: Set<Int> = []) -> [Athlete] {
        var used = Set(assigned?.values.map(\.id) ?? []).union(resting), result: [Athlete] = [], vacancies: [Int] = []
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

    /// A `resting` back sits out, and the next backs on the depth chart share the series as the top two would.
    /// The staff also weighs what each back has done carrying the ball for the club this season (`form`, #474).
    func backToStartSeries(wear: [Int: Double], work: [Int: BackfieldWorkload], draw: Double, resting: Int? = nil,
                           form: [Int: RunForm]? = nil) -> Int? {
        guard let backs=byPosition[.rb]?.filter({ $0.id != resting }), let lead=backs.first else { return nil }
        guard let relief=backs.dropFirst().first, work[lead.id] != nil || work[relief.id] != nil else { return lead.id }
        let difference=Double(lead.grade-relief.grade)
        let fatigue=wear[lead.id,default:0]-wear[relief.id,default:0]
        let usualShare=min(0.55,max(0.025,0.24-0.016*difference+0.24*fatigue))
        let reliefShare=min(0.55,max(0.025,RunGameForm.seriesShare(usualShare, lead: form?[lead.id], relief: form?[relief.id])))
        return draw < reliefShare ? relief.id : lead.id
    }

    func offensiveUnit(twoEnds: Bool, wear: [Int: Double], quarterback: Athlete? = nil, continuingBack: Int? = nil,
                       sustainedWork: Double = 0, restingBack: Int? = nil) -> [Athlete] {
        let slots = ScrimmagePersonnel(twoTightEnds: twoEnds, nickel: false).offenseSlots
        var assigned = quarterback.map { [0: $0] } ?? [:]
        if let continuingBack, let backs = byPosition[.rb]?.filter({ $0.id != restingBack }),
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
        for (slot, end) in zip(twoEnds ? [9, 10] : [9], tightEnds(for: twoEnds ? 2 : 1, wear: wear)) { assigned[slot] = end }
        return unit(slots, wear: wear, wideouts: receivers(for: twoEnds ? 2 : 3, wear: wear),
                    assigned: assigned, resting: restingBack.map { [$0] } ?? [])
    }

    func offensiveUnit(for package: OffensivePackage, using regular: [Athlete],
                       wear: [Int: Double], heavyJumbo: Bool = false, restingBack: Int? = nil) -> [Athlete]? {
        let fixed = Array(regular.prefix(7))
        var used = Set(fixed.map(\.id))
        var eligible: [Athlete] = []
        let hasTwoEnds = heavyJumbo && package == .jumbo
            && (byPosition[.te] ?? []).filter { !used.contains($0.id) }.count >= 2
        let assignments = package.extraSlots(twoEnds: hasTwoEnds)
        let endCount = assignments.filter { $0 == .te }.count
        var ends = tightEnds(for: endCount, wear: wear).filter { !used.contains($0.id) }[...]
        for position in assignments {
            let player: Athlete?
            if position == .rb {
                guard regular[1].position == .rb else { return nil }
                // Look for a lead blocker among the next backs without disturbing the series carrier.
                let backs = (byPosition[.rb] ?? []).filter { !used.contains($0.id) && $0.id != restingBack }.prefix(2)
                func leadGrade(_ back: Athlete) -> Double {
                    back.passProtectionHelp * 0.65 + back.skills.power * 0.35 - 8 * wear[back.id, default: 0]
                }
                player = backs.max { leadGrade($0) < leadGrade($1) }
            } else if position == .te {
                player = ends.popFirst() ?? firstAvailable(.te, excluding: used, wear: wear)
            } else {
                player = firstAvailable(position, excluding: used, wear: wear)
            }
            guard let player else { return nil }
            used.insert(player.id)
            eligible.append(player)
        }
        return fixed + eligible
    }

    func defensiveUnit(personnel: ScrimmagePersonnel, against offense: [Athlete], wear: [Int: Double],
                       frontLoad: [Int: Double] = [:]) -> [Athlete] {
        var personnel = personnel
        return defensiveUnit(personnel: &personnel, against: offense, wear: wear, frontLoad: frontLoad)
    }

    func defensiveUnit(personnel: inout ScrimmagePersonnel, against offense: [Athlete], wear: [Int: Double],
                       frontLoad: [Int: Double], nickelDraw: Double? = nil, passingFront: Bool = false) -> [Athlete] {
        var slots = personnel.defenseSlots
        // Fill the outside jobs and high safeties before choosing a fifth defensive back.
        if personnel.nickel { slots[6] = .cb }
        personnel.nickelSafety = nil
        var front = rotatedFront(wear: wear, load: frontLoad).filter { slots[$0.key] == $0.value.position }
        var linebackers = passingFront && personnel.nickel ? passingDownLinebackers(for: slots, wear: wear) : [:]
        if linebackers.isEmpty {
            linebackers = linebackerRelief(for: slots, wear: wear, load: frontLoad)
        }
        front.merge(linebackers) { current, _ in current }
        var defense = unit(slots, wear: wear, assigned: front)
        guard personnel.nickel else { return defense }
        // The depth chart supplies the same two outside corners as the base defense.
        // Move a starter inside when his gain there outweighs the cost on his boundary.
        let boundary = [defense[6], defense[7]], addition = defense[8]
        defense[6] = addition
        defense[7] = boundary[0]
        defense[8] = boundary[1]
        if let nickelDraw, boundary.allSatisfy({ $0.position == .cb }),
           defense[9...10].allSatisfy({ $0.position == .s }),
           let safety = firstAvailable(.s, excluding: Set(defense.map(\.id)).subtracting([addition.id]), wear: wear),
           prefersNickelSafety(safety, over: addition, against: offense, wear: wear, passingFront: passingFront, draw: nickelDraw) {
            defense[6] = safety
            personnel.nickelSafety = true
            return defense
        }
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

    /// The fifth defensive back can still cover a receiver, but carries more of the box work when
    /// both inside eligibles are tight ends. On clearly passing downs the staff favors recovery speed.
    private func prefersNickelSafety(_ safety: Athlete, over corner: Athlete, against offense: [Athlete],
                                     wear: [Int: Double], passingFront: Bool, draw: Double) -> Bool {
        if corner.position != .cb { return true }
        let tightEnds = offense[9...10].filter { $0.position == .te }.count
        let physical = tightEnds == 2 ? 0.28 : 0.13
        let range = passingFront ? 0.38 : (tightEnds == 2 ? 0.20 : 0.32)
        func grade(_ player: Athlete) -> Double {
            let skills = player.skills
            return physical * skills.power + range * skills.speed + 0.28 * skills.technique
                + (0.72 - physical - range) * skills.awareness - 9 * wear[player.id, default: 0]
        }
        // Mix the looks when both reserves fit. Two tight ends give the safety more box work,
        // especially before the offense is forced to throw.
        let typicalShare = tightEnds == 2 ? 0.43 : 0.18
        let coverageRead = passingFront ? 0.08 : 0
        let share = chance(typicalShare + (grade(safety) - grade(corner)) * 0.035 - coverageRead)
        return draw < share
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

    /// The coordinator sets his four-man front against the blockers in front of it. On each side he compares the
    /// end outside the tackle and the tackle over the guard with the same two players exchanged, and on a passing
    /// down in a sub package with a healthy third end inside or outside. A pass rush gets home through its best
    /// duel, so putting a rusher where he wins most is worth more than the sum of the two ratings suggests. A front
    /// that leaves a lighter player inside or a tackle on the edge gives up run fits, and those cost more on a down
    /// that could be a handoff. He judges his own players as they are and the opposing blockers by his staff's read.
    /// A draw of 0 always makes a move that clears the bar; the game's separate front stream mixes his looks.
    func alignFront(_ defense: inout [Athlete], against offense: [Athlete], wear: [Int: Double],
                    passingFront: Bool, subPackage: Bool, draw: Double = 0) -> FrontAlignment? {
        let front: Set<Position> = [.edge, .dt]
        guard defense.count == 11, offense.count == 11, defense[0...3].allSatisfy({ front.contains($0.position) })
        else { return nil }
        // In a sub package on a passing down he picks his freshest best pass rushers off the bench, by their true
        // ratings, without touching the depth chart: one end and one tackle (#310). On the human GM's club he takes
        // the first rested reserve in the GM's depth order, and a reserve only comes in for a player at another
        // position (a third end inside), never ahead of the GM's starter at his own position (#423).
        let onField = Set(defense.map(\.id))
        let depthOrder = club.plan.gmLineup == true
        func bench(_ position: Position, _ rush: (Skills) -> Double) -> Athlete? {
            let rested = (byPosition[position] ?? []).filter {
                !onField.contains($0.id) && wear[$0.id, default: 0] < rotationThresholds[$0.id, default: 0.85]
            }
            if depthOrder { return rested.first }
            return rested.max { (rush($0.skills) - 7 * wear[$0.id, default: 0], $1.id) < (rush($1.skills) - 7 * wear[$1.id, default: 0], $0.id) }
        }
        let rotating = passingFront && subPackage
        let reserve = rotating ? bench(.edge, \.edgeRush) : nil
        let reserveTackle = rotating && !depthOrder ? bench(.dt, \.interiorRush) : nil
        let runWeight = passingFront ? 0.22 : 0.85
        let center = read(offense[4])

        func value(_ inside: Athlete, _ outside: Athlete, side: InteriorEdgeSide) -> Double {
            let tackle = read(offense[side == .offensiveLeft ? 2 : 6])
            let guardSkills = read(offense[side == .offensiveLeft ? 3 : 5])
            let insideRush = inside.skills.interiorRush - 7 * wear[inside.id, default: 0]
            let outsideRush = outside.skills.edgeRush - 7 * wear[outside.id, default: 0]
            let overGuard = 0.75 * guardSkills.interiorProtection(alongside: center)
                + 0.25 * center.interiorProtection(alongside: guardSkills)
            let overTackle = tackle.edgeProtection(width: outside.style.vertical,
                                                   speedAdvantage: outside.skills.speed - outside.skills.power)
            let soft = 0.06
            let rush = log(exp(soft * (insideRush - overGuard)) + exp(soft * (outsideRush - overTackle))) / soft
            // The inside player has to anchor against a double team; the end has to set the edge.
            let anchor = 0.65 * inside.skills.power + 0.35 * inside.skills.technique
            let contain = 0.45 * outside.skills.power + 0.30 * outside.skills.awareness + 0.25 * outside.skills.speed
            return rush + runWeight * (anchor + contain)
        }

        let adaptation = club.plan.defensiveAdaptation ?? 0.5
        let bar = (passingFront ? 2.5 : 4.0) - 2 * adaptation
        var best: (gain: Double, side: InteriorEdgeSide, inside: Athlete, outside: Athlete, exchanged: Bool)?
        for side in InteriorEdgeSide.allCases {
            let tackle = defense[side.inside], end = defense[side.outside]
            let original = value(tackle, end, side: side)
            var options = [(inside: end, outside: tackle, exchanged: true)]
            if let reserve {
                options.append((inside: end, outside: reserve, exchanged: false))
                options.append((inside: reserve, outside: end, exchanged: false))
                if tackle.position == .dt, !depthOrder { options.append((inside: tackle, outside: reserve, exchanged: false)) }
            }
            if let reserveTackle, end.position == .edge {
                options.append((inside: reserveTackle, outside: end, exchanged: false))
            }
            for option in options {
                let gain = value(option.inside, option.outside, side: side) - original
                if gain > bar, gain > (best?.gain ?? -.infinity) {
                    best = (gain, side, option.inside, option.outside, option.exchanged)
                }
            }
        }
        // A clear edge is used every time; a marginal one is a look the coordinator mixes in.
        guard let best, draw < 0.35 + (best.gain - bar) / 6 else { return nil }
        defense[best.side.inside] = best.inside
        defense[best.side.outside] = best.outside
        return FrontAlignment(side: best.side, insideEnd: best.inside.position == .edge,
                              outsideTackle: best.outside.position == .dt)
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
                 down: Int, distance: Int, spot: Int, draw: Double,
                 offensivePackage: OffensivePackage? = nil, empty: Bool = false) -> DefensivePackage {
        var subRate = nickelRate(against: offense, quarter: quarter, seconds: seconds, margin: margin,
                                 down: down, distance: distance, spot: spot)
        if empty { subRate += (1 - subRate) * 0.65 }
        else if offensivePackage?.usesLeadBack == true || offensivePackage == .jumbo { subRate *= 0.77 }
        guard draw < subRate else { return .base }
        let wide = empty || offense.suffix(4).filter { $0.position == .wr }.count >= 3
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

/// One side of the front after the coordinator moved a player across the tackle-guard line.
struct FrontAlignment: Equatable {
    let side: InteriorEdgeSide
    let insideEnd, outsideTackle: Bool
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
    /// A third safety replaces the extra corner in the nickel slot. Older gamebooks omit it.
    var nickelSafety: Bool?
    var insideEdge: InteriorEdgeSide?
    /// A defensive tackle lined up outside the offensive tackle on this side. Absent from older gamebooks.
    var outsideTackle: InteriorEdgeSide?
    var emergencyPlayers: [Int]?
    var underCenter: Bool?
    var offensivePackage: OffensivePackage?
    var emptyBackfield: Bool?

    private static let offensiveFront: [Position] = [.qb,.rb,.ot,.og,.c,.og,.ot]
    private static let offenseBase = offensiveFront + [.wr,.wr,.te]
    private static let twoEndOffense = offenseBase + [.te]
    private static let threeWideOffense = offenseBase + [.wr]
    private static let baseDefense: [Position] = [.edge,.dt,.dt,.edge,.lb,.lb,.lb,.cb,.cb,.s,.s]
    private static let nickelDefense: [Position] = [.edge,.dt,.dt,.edge,.lb,.lb,.cb,.cb,.cb,.s,.s]

    var offenseSlots: [Position] {
        if let offensivePackage { return Self.offensiveFront + offensivePackage.extraSlots(twoEnds: twoTightEnds) }
        return twoTightEnds ? Self.twoEndOffense : Self.threeWideOffense
    }

    func routeEligible(at slot: Int) -> Bool {
        (7...10).contains(slot) && (slot != 10 || offensivePackage != .jumbo)
    }

    func boundaryReceiver(at slot: Int) -> Bool {
        slot == 7 || (slot == 8 && offenseSlots[8] == .wr)
    }

    func initialRouteEligible(at slot: Int) -> Bool {
        routeEligible(at: slot) && (slot != 10 || offensivePackage?.usesLeadBack != true)
    }
    var defenseSlots: [Position] {
        var slots = nickel ? Self.nickelDefense : Self.baseDefense
        if nickel, let dimeBack { slots[5] = dimeBack }
        if nickel, nickelSafety == true { slots[6] = .s }
        if let insideEdge { slots[insideEdge.inside] = .edge }
        if let outsideTackle { slots[outsideTackle.outside] = .dt }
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
    let passer, back: Athlete
    private(set) var edge, tackle: Athlete
    private(set) var target, corner: Athlete
    private let receiverDraw: Double
    /// The offensive staff's read of the opponent's players, from the weekly plan.
    private let attackerRead: [Int: Skills]?
    /// This snap's wear on the defensive front (#297), so the offense's read sees a tired lineman as tired.
    private let frontWear: [Int: Double]
    private(set) var backReadAlignment: BackReadAlignment?
    private(set) var protection, rush: Double
    let pursuit: Double
    private(set) var wideZoneBlock, downhillBlock: Double
    var runConcept: HandoffConcept
    var runBlock: Double { runConcept == .wideZone ? wideZoneBlock : downhillBlock }

    static func passProtection(tackleTechnique: Double, tacklePower: Double, interior: Double) -> Double {
        tackleTechnique * 0.47 + tacklePower * 0.25 + interior * 0.28
    }

    /// The offense's staff read of an opposing player. A club outside a league sees him as he is.
    func offenseRead(_ player: Athlete) -> Skills {
        guard let read = attackerRead?[player.id] else { return player.skills }
        return FrontFatigue.worn(read, wear: frontWear[player.id, default: 0])
    }

    var edgeMatchup: ProtectionDuel { edgeMatchup(rusherSkills: edge.skills) }

    /// The edge matchup as the offensive staff sees it on film before the game.
    var plannedEdgeMatchup: ProtectionDuel { edgeMatchup(rusherSkills: offenseRead(edge)) }

    private func edgeMatchup(rusherSkills rush: Skills) -> ProtectionDuel {
        ProtectionDuel(lane: .edge, blocker: tackle, rusher: edge,
                       protection: tackle.skills.edgeProtection(width: edge.style.vertical,
                                                                 speedAdvantage: rush.speed - rush.power),
                       rush: rush.edgeRush)
    }

    /// The other tackle against the other edge, on the far side of the formation.
    var farEdgeMatchup: ProtectionDuel {
        let left = tackle.id == offense[2].id
        let blocker = offense[left ? 6 : 2], rusher = defense[left ? 0 : 3]
        return ProtectionDuel(lane: .edge, blocker: blocker, rusher: rusher,
                              protection: blocker.skills.edgeProtection(width: rusher.style.vertical,
                                                                        speedAdvantage: rusher.skills.speed - rusher.skills.power),
                              rush: rusher.skills.edgeRush)
    }

    func interiorMatchup(overCenter: Bool) -> ProtectionDuel { interiorMatchup(overCenter: overCenter, planned: false) }

    /// The opposite guard against the other defensive tackle, beside the center (#430).
    var secondInteriorMatchup: ProtectionDuel { secondInteriorMatchup(planned: false) }

    /// The same matchup as the offensive staff sees it on film: the opponent by its read, its own guard exactly.
    var plannedSecondInteriorMatchup: ProtectionDuel { secondInteriorMatchup(planned: true) }

    private func secondInteriorMatchup(planned: Bool) -> ProtectionDuel {
        let left = tackle.id == offense[2].id
        let blocker = offense[left ? 5 : 3], center = offense[4], rusher = defense[left ? 1 : 2]
        let rush = (planned ? offenseRead(rusher) : rusher.skills).interiorRush
        return ProtectionDuel(lane: .interior, blocker: blocker, rusher: rusher,
                              protection: blocker.skills.interiorProtection(alongside: center.skills), rush: rush)
    }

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
        let inside = target.id != offense[7].id && (target.id != offense[8].id || !personnel.boundaryReceiver(at: 8))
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
        if personnel.offensivePackage != nil || personnel.emptyBackfield == true {
            let receivers = (7...10).filter { personnel.routeEligible(at: $0) }.map { offense[$0] }
            let available = ([back] + receivers).filter { $0.id != target.id && $0.id != reserved }
            let ends = available.filter { $0.position == .te || $0.position == .rb }
            let preferred = ends.isEmpty ? available : ends
            let ranked = preferred.sorted { fit($0) > fit($1) }
            return draw < 0.76 ? ranked[0] : ranked[min(1, ranked.count - 1)]
        }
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
        let alignments = [(7, 0.31), (8, 0.25), (9, 0.20), (10, 0.24)]
        // The original call specifies a detached route or a release from the line.
        // The depth chart also supplies the assigned alignment for an emergency replacement.
        guard let originalSlot = offense.firstIndex(where: { $0.id == target.id }) else { return }
        let attached = personnel.offenseSlots[originalSlot] == .te
        var previous = 0.0, ticket = 0.0, share = 0.0
        var choices = [(slot: Int, weight: Double)]()
        for (slot, frequency) in alignments {
            let start = previous
            previous += frequency
            guard personnel.initialRouteEligible(at: slot), (personnel.offenseSlots[slot] == .te) == attached else { continue }
            ticket += max(0, min(frequency, receiverDraw - start))
            share += frequency
            // The coordinator weighs the opposing marker through his staff's film read.
            let marker = offenseRead(defense[personnel.coverSlot(forReceiver: slot)])
            let receiver = offense[slot]
            let route = receiver.skills.hands * 0.28 + receiver.skills.speed * speedWeight
                + receiver.skills.technique * (0.72 - speedWeight)
            let coverage = marker.speed * speedWeight + marker.awareness * 0.28
                + marker.technique * (0.72 - speedWeight)
            let boundary = sideline && personnel.boundaryReceiver(at: slot) ? 1.7 : 1.0
            let weight = boundary * frequency * exp(min(1.1, max(-1.1, (route - coverage) / 21)))
            choices.append((slot, weight))
        }
        guard choices.count > 1 else { return }
        var point = ticket / share * choices.reduce(0) { $0 + $1.weight }
        for (slot, weight) in choices {
            point -= weight
            if point <= 0 || slot == choices.last?.slot {
                target = offense[slot]
                corner = defense[personnel.coverSlot(forReceiver: slot)]
                return
            }
        }
    }

    mutating func callBackfieldRoute(for attack: Attack, draw: inout RandomSource) {
        let base: Double, slotShare: Double
        switch attack {
        case .quick: (base, slotShare) = (0.18, 0.33)
        case .zone: (base, slotShare) = (0.14, 0.15)
        case .spread: (base, slotShare) = (0.10, 0.62)
        case .protected: (base, slotShare) = (0.055, 0.12)
        }
        func shortWindow(for receiver: Athlete, against marker: Athlete) -> Double {
            let cover = CoverageDuties.grade(offenseRead(marker), in: .quarters)
            let separation = Passing.ordinaryRouteSeparation(receiver.skills, deep: false)
            return chance(separation + (70 - cover) * 0.009)
        }
        // Compare the likely short windows before the defense rotates.
        let backfieldWindow = shortWindow(for: back, against: defense[4])
        let slotWindow = shortWindow(for: back, against: defense[6])
        let backWindow = backfieldWindow + (slotWindow - backfieldWindow) * slotShare
        let fit = max(0.4, min(1.8, backWindow / shortWindow(for: target, against: corner)))
        guard draw.unit() < base * fit else { return }
        // A flexed back draws the defense's slot assignment, a nickel back or a base linebacker.
        let slotDraw = draw.unit()
        backReadAlignment = personnel.emptyBackfield == true || slotDraw < slotShare ? .slot : .backfield
        target = back
        corner = defense[backReadAlignment == .slot ? 6 : 4]
    }

    init(attackers: AvailableRoster, defenders: AvailableRoster, nickel: Bool, heavy: Bool,
         targetDraw: Double, leftEdge: Bool, offensiveWear: [Int: Double], defensiveWear: [Int: Double],
         selectedOffense: [Athlete]? = nil, requestDime: Bool = false, passingFront: Bool = false,
         dimeDraw: Double = 0, frontLoad: [Int: Double] = [:], frontDraw: Double? = nil, nickelDraw: Double? = nil,
         offensivePackage: OffensivePackage? = nil, empty: Bool = false) {
        var personnel = ScrimmagePersonnel(twoTightEnds: heavy, nickel: nickel,
                                           offensivePackage: offensivePackage, emptyBackfield: empty ? true : nil)
        let offense = selectedOffense ?? attackers.offensiveUnit(twoEnds: heavy, wear: offensiveWear)
        var defense = defenders.defensiveUnit(personnel: &personnel, against: offense, wear: defensiveWear,
                                               frontLoad: frontLoad, nickelDraw: requestDime ? nil : nickelDraw,
                                               passingFront: passingFront)
        if requestDime && nickel, let sixth = defenders.dimeBack(behind: defense, against: offense, wear: defensiveWear,
                                                                       draw: dimeDraw) {
            defense[5] = sixth
            personnel.dimeBack = sixth.position
        }
        // Without a front draw only a passing-down look is set, as a caller before #21 expected.
        if let alignDraw = frontDraw ?? (passingFront ? 0 : nil),
           let moved = defenders.alignFront(&defense, against: offense, wear: defensiveWear, passingFront: passingFront,
                                            subPackage: nickel, draw: alignDraw) {
            if moved.insideEnd { personnel.insideEdge = moved.side }
            if moved.outsideTackle { personnel.outsideTackle = moved.side }
        }
        personnel.recordEmergencyPlayers(offense: offense, defense: defense)
        // The front plays each snap on the legs it has left (#297). Selection above already weighed wear.
        defense = defense.map { FrontFatigue.worn($0, wear: defensiveWear[$0.id, default: 0]) }
        frontWear = Dictionary(uniqueKeysWithValues: defense.filter { FrontFatigue.applies(to: $0.position) }
            .map { ($0.id, defensiveWear[$0.id, default: 0]) })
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
        default: receiverIndex = personnel.initialRouteEligible(at: 10) ? 10 : 7
        }
        target = offense[receiverIndex]
        corner = defense[personnel.coverSlot(forReceiver: receiverIndex)]
        let side = Self.side(offense: offense, defense: defense, left: leftEdge)
        (edge, tackle, protection, rush) = (side.edge, side.tackle, side.protection, side.rush)
        (wideZoneBlock, downhillBlock) = (side.wideZoneBlock, side.downhillBlock)
        runConcept = attackers.club.plan.offense == .zone ? .wideZone : .downhill
        let insideRush = (defense[1].skills.power + defense[2].skills.technique) / 2
        pursuit = (insideRush + defense[4].skills.awareness + defense[5].skills.speed) / 3
    }

    private struct Side {
        let edge, tackle: Athlete
        let protection, rush, wideZoneBlock, downhillBlock: Double
    }

    /// The featured tackle and edge on one side of the formation, and the unit numbers that follow from them.
    private static func side(offense: [Athlete], defense: [Athlete], left: Bool) -> Side {
        let edge = defense[left ? 3 : 0], blocker = offense[left ? 2 : 6]
        let tackle = blocker.skills
        let interior = (offense[3].skills.power + offense[4].skills.awareness + offense[5].skills.power) / 3
        let insideRush = (defense[1].skills.power + defense[2].skills.technique) / 2
        let playsideGuard = offense[left ? 3 : 5]
        return Side(edge: edge, tackle: blocker,
                    protection: passProtection(tackleTechnique: tackle.technique, tacklePower: tackle.power, interior: interior),
                    rush: edge.skills.technique * 0.38 + edge.skills.speed * 0.34 + insideRush * 0.28,
                    wideZoneBlock: (playsideGuard.skills.speed + tackle.technique + interior) / 3,
                    downhillBlock: (tackle.power + interior * 2) / 3)
    }

    /// The other tackle against the other edge as the offensive staff sees it on film before the game.
    var plannedFarEdgeMatchup: ProtectionDuel {
        let far = farEdgeMatchup, read = offenseRead(far.rusher)
        return ProtectionDuel(lane: .edge, blocker: far.blocker, rusher: far.rusher,
                              protection: far.blocker.skills.edgeProtection(width: far.rusher.style.vertical,
                                                                            speedAdvantage: read.speed - read.power),
                              rush: read.edgeRush)
    }

    /// Before a called pass the offense sets its protection toward the edge rusher it fears more, as its staff
    /// reads the two tackle-and-edge matchups (#569). The back's chip, the guard's slide and the charted near
    /// side all follow. The wider the gap between the two threats, the more often the call goes that way.
    mutating func aimProtection(draw: Double) {
        let gap = plannedFarEdgeMatchup.advantage - plannedEdgeMatchup.advantage
        guard gap > 0, draw < Self.protectionAim(gap: gap) else { return }
        let side = Self.side(offense: offense, defense: defense, left: tackle.id != offense[2].id)
        (edge, tackle, protection, rush) = (side.edge, side.tackle, side.protection, side.rush)
        (wideZoneBlock, downhillBlock) = (side.wideZoneBlock, side.downhillBlock)
    }

    /// How often the protection turns to the other side when that edge matchup reads `gap` points more dangerous:
    /// a clear mismatch nearly always draws the call, a small one sometimes.
    static func protectionAim(gap: Double) -> Double { min(0.9, gap / 12) }
}
