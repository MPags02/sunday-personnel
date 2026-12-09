import Foundation

public struct ScoutedRating: Identifiable, Codable, Equatable {
    public let id: Int
    public let label: String
    public let low, high: Int?
    public let evidence: String
    public internal(set) var twoYearChange: String? = nil
    /// True when the range is the league-wide read from public tape, not the club's own scouting (#559).
    public internal(set) var publicTape: Bool? = nil
    public var originalEstimate: String? {
        guard let low, let high else { return nil }
        let current = "\(low)–\(high)"
        return twoYearChange.map { current + " · 2-year change " + $0 } ?? current
    }
}

enum PersonnelSkill: Int, Codable {
    case power, speed, technique, awareness, hands, stamina

    var key: WritableKeyPath<Skills, Double> {
        switch self {
        case .power: return \.power
        case .speed: return \.speed
        case .technique: return \.technique
        case .awareness: return \.awareness
        case .hands: return \.hands
        case .stamina: return \.stamina
        }
    }

    static func report(at position: Position) -> [(PersonnelSkill, String)] {
        let core: [(PersonnelSkill, String)]
        switch position {
        case .qb: core = [(.power,"Arm strength"), (.technique,"Ball placement"), (.awareness,"Coverage processing"), (.speed,"Mobility")]
        case .wr: core = [(.speed,"Speed"), (.hands,"Catching"), (.technique,"Route running"), (.awareness,"Coverage reads"), (.power,"Strength")]
        case .te: core = [(.hands,"Catching"), (.power,"Strength"), (.technique,"Technique"), (.speed,"Speed"), (.awareness,"Awareness")]
        case .rb: core = [(.speed,"Speed"), (.awareness,"Vision"), (.power,"Power"), (.hands,"Ball handling"), (.technique,"Running technique")]
        case .ot,.og,.c: core = [(.power,"Anchor strength"), (.technique,"Hand technique"), (.awareness,"Pressure recognition"), (.speed,"Movement speed")]
        case .edge,.dt: core = [(.power,"Play strength"), (.technique,"Rush technique"), (.speed,"Closing speed"), (.awareness,"Play recognition")]
        case .cb,.s,.lb: core = [(.speed,"Closing speed"), (.technique,"Coverage technique"), (.awareness,"Play recognition"), (.power,"Play strength")]
        case .k,.p: core = [(.power,"Leg strength"), (.technique,"Placement"), (.awareness,"Awareness")]
        }
        return core + [(.stamina, "Stamina")]
    }

    var workoutWeight: Double {
        switch self {
        case .speed, .power: return 1
        case .hands, .stamina: return 0.65
        default: return 0
        }
    }
}

extension ScoutMethod {
    func evidenceWeight(for skill: PersonnelSkill, role: PlayerRole? = nil) -> Double {
        switch self {
        case .workout: return skill.workoutWeight
        case .interview: return skill == .awareness ? 1 : 0
        case .film:
            // Early careers could file game film without a role.
            return role?.filmWeight(for: skill.key) ?? (skill == .technique ? 0.5 : 0)
        }
    }
}

public struct ScoutAssignment: Identifiable {
    public let method: ScoutMethod
    public let roleName: String?
    public let firstLook, crossCheck: [String]
    var chartsRushTiming = false
    var chartsRunFits = false
    var chartsPickups = false
    public var id: String { roleName ?? method.rawValue }
    public var coverage: [String] {
        var lines: [String] = []
        if !firstLook.isEmpty { lines.append("First look · " + firstLook.joined(separator: ", ")) }
        if !crossCheck.isEmpty { lines.append("Cross-check · " + crossCheck.joined(separator: ", ")) }
        if chartsRushTiming { lines.append("Chart when he presses a block or gets downhill.") }
        if chartsRunFits { lines.append("Chart contact depth and first-contact stops.") }
        if chartsPickups { lines.append("Chart which assigned rushers he gets in front of.") }
        return lines
    }
}

public extension Prospect {
    func originalSkillRatings(observer: Int) -> [ScoutedRating] {
        if let filedSkillRatings { return filedSkillRatings[observer] ?? [] }
        return individualRatings(observer: observer, using: visits).filter { $0.low != nil }
    }

    /// Plan from the public tape inventory and previously filed sources alone.
    var scoutingAssignments: [ScoutAssignment] {
        guard teamID == nil else { return [] }
        let roles = PlayerRole.options(at: athlete.position).filter {
            (!$0.chartsRunFits && !$0.chartsBackfieldProtection) || assignment(for: $0) != nil
        }
        let skills = PersonnelSkill.report(at: athlete.position)
        var choices: [(ScoutMethod, PlayerRole?)] = roles.filter { assignment(for: $0)?.reps != 0 }.map { (.film, $0) }
        choices += [(.workout, nil), (.interview, nil)]
        let covered = Set(skills.compactMap { skill, _ -> PersonnelSkill? in
            visits.contains { visit in
                let role = roles.first { $0.name == visit.roleName }
                if let role, visit.method == .film, let file = assignment(for: role), file.skillSample(for: skill).count == 0 { return false }
                return visit.method.evidenceWeight(for: skill, role: role) > 0
            } ? skill : nil
        })
        return choices.compactMap { method, role in
            guard !visits.contains(where: { $0.method == method && $0.roleName == role?.name }) else { return nil }
            let measures = skills.filter { skill, _ in
                if let role, let file = assignment(for: role), file.skillSample(for: skill).count == 0 { return false }
                return method.evidenceWeight(for: skill, role: role) > 0
            }
            return ScoutAssignment(method: method, roleName: role?.name,
                                   firstLook: measures.filter { !covered.contains($0.0) }.map { $0.1 },
                                   crossCheck: measures.filter { covered.contains($0.0) }.map { $0.1 },
                                   chartsRushTiming: athlete.position == .rb && role?.chartsBackfieldProtection == false
                                       && role.flatMap { assignment(for: $0) } != nil,
                                   chartsRunFits: role?.chartsRunFits == true,
                                   chartsPickups: role?.chartsBackfieldProtection == true)
        }
    }

    /// Reconstruct the file using only visits already earned. Reading it never advances the career RNG.
    func individualRatings(observer: Int) -> [ScoutedRating] {
        var ratings = individualRatings(observer: observer, using: visits)
        if let outlook = DraftGrowthOutlook(position: athlete.position, age: athlete.age, publicRank: publicRank) {
            for index in ratings.indices {
                ratings[index].twoYearChange = outlook.estimate(for: ratings[index])
            }
        }
        return ratings
    }

    /// The GM can put a particular job on this board. Keep its measured traits together
    /// and leave all other skills in the usual positional order.
    func boardSkillRatings(observer: Int) -> [ScoutedRating] {
        let ratings = individualRatings(observer: observer)
        guard let boardRole, let role = PlayerRole.options(at: athlete.position).first(where: { $0.name == boardRole }) else { return ratings }
        let workout = role.protectionWorkout(at: athlete.position)
        func priority(_ rating: ScoutedRating) -> Double {
            guard let skill = PersonnelSkill(rawValue: rating.id) else { return 0 }
            let share = max(role.contribution(of: skill), workout.first { $0.skill == skill }?.share ?? 0)
            guard share > 0 else { return 0 }
            return (rating.low == nil ? 1 : 2) + share
        }
        return ratings.sorted { priority($0) > priority($1) }
    }

    /// Every rating on the report, in board order (#559). A rating the club has not scouted carries the wide range
    /// anyone can draw from public tape, the same for every club; a visit replaces it with the club's own narrower
    /// read. It is for the GM's screens only: no decision or filed report reads it, and it takes no draw.
    func displayedSkillRatings(observer: Int) -> [ScoutedRating] {
        let outlook = DraftGrowthOutlook(position: athlete.position, age: athlete.age, publicRank: publicRank)
        return boardSkillRatings(observer: observer).map { rating in
            guard rating.low == nil, let skill = PersonnelSkill(rawValue: rating.id) else { return rating }
            let range = publicSkillRange(skill)
            var shown = ScoutedRating(id: rating.id, label: rating.label, low: range.low, high: range.high,
                                      evidence: "Public tape · " + rating.evidence)
            shown.publicTape = true
            shown.twoYearChange = outlook?.estimate(for: shown)
            return shown
        }
    }
}

extension Prospect {
    /// The public read of one skill: broadcast tape and listed measurables place it within about fifteen points.
    /// Its error comes from its own seeded stream, so it is the same on every screen and in every saved career.
    func publicSkillRange(_ skill: PersonnelSkill) -> (low: Int, high: Int) {
        var noise = RandomSource(seed: (UInt64(athlete.id) &* 313_373 &+ UInt64(skill.rawValue + 1) &* 41_011) ^ 0x7075_626c_6963_7461)
        let error = (noise.unit() + noise.unit() - 1) * 12
        let center = min(99, max(25, Int((athlete.skills[keyPath: skill.key] + error).rounded())))
        return (max(25, center - 15), min(99, center + 15))
    }

    mutating func fileSkillRatings(currentClub: Int?) {
        guard filedSkillRatings == nil else { return }
        var observers = Set(otherClubFiles?.keys.map { $0 } ?? [])
        observers.formUnion(visits.compactMap(\.observingClub))
        if !visits.isEmpty, let club = workingClub ?? currentClub { observers.insert(club) }
        var filed: [Int: [ScoutedRating]] = [:]
        for club in observers {
            let file = collegeCopy(for: club, previous: currentClub)
            guard !file.visits.isEmpty else { continue }
            let observed = file.individualRatings(observer: club).filter { $0.low != nil }
            if !observed.isEmpty { filed[club] = observed }
        }
        if !filed.isEmpty { filedSkillRatings = filed }
    }

    func individualRatings(observer: Int, using visits: [ScoutVisit]) -> [ScoutedRating] {
        let roles = PlayerRole.options(at: athlete.position)
        return PersonnelSkill.report(at: athlete.position).map { rating, label in
            var total = 0.0, weighted = 0.0
            var sources: [String] = []
            var tapeObserver: Int?
            for visit in visits {
                let relevance: Double, source: String, salt: Int
                switch visit.method {
                case .film:
                    if let i = roles.firstIndex(where: { $0.name == visit.roleName }) {
                        relevance = visit.method.evidenceWeight(for: rating, role: roles[i])
                        source = roles[i].name + " film"
                        salt = i + 1
                        if let file = assignment(for: roles[i]) {
                            let sample = file.skillSample(for: rating)
                            guard relevance > 0, sample.count > 0 else { continue }
                            if tapeObserver == nil { tapeObserver = visit.observingClub ?? observer }
                            let read = file.reading(role: roles[i], skill: rating, staff: visit.weight ?? 160,
                                                    observer: visit.observingClub ?? observer, playerID: id)
                            let weight = 10_000 * relevance / read.variance
                            weighted += read.center * weight
                            total += weight
                            sources.append(source + " (\(sample.count) \(sample.unit))")
                            continue
                        }
                    } else {
                        relevance = visit.method.evidenceWeight(for: rating)
                        source = "Game film"
                        salt = 0
                    }
                case .workout:
                    relevance = visit.method.evidenceWeight(for: rating)
                    source = "Position workout"
                    salt = 20
                case .interview:
                    relevance = visit.method.evidenceWeight(for: rating)
                    source = "Interview"
                    salt = 21
                }
                guard relevance > 0 else { continue }
                let weight = max(1, Double(visit.weight ?? 160) * relevance)
                let seed = UInt64(athlete.id) &* 313_373 &+ UInt64((visit.observingClub ?? observer) + 1) &* 9_973
                    &+ UInt64(rating.rawValue + 1) &* 41_011 &+ UInt64(salt) &* 739
                var noise = RandomSource(seed: seed)
                let error = (noise.unit() * 2 - 1) * 10 / sqrt(weight / 100)
                weighted += (athlete.skills[keyPath: rating.key] + error) * weight
                total += weight
                sources.append(source)
            }
            guard total > 0 else {
                let hint: String
                if rating == .awareness { hint = "Try an interview" }
                else if rating.workoutWeight > 0 { hint = "Try a workout" }
                else if let role = roles.first(where: { $0.filmWeight(for: rating.key) > 0 && assignment(for: $0)?.reps != 0 }) {
                    hint = "Study " + role.name.lowercased() + " film"
                } else { hint = "No college tape for this skill" }
                return ScoutedRating(id: rating.rawValue, label: label, low: nil, high: nil, evidence: hint)
            }
            // A tiny college sample is anchored by the broad personnel file.
            // Workouts and legacy reports retain their original standalone estimates.
            var movementRangeAdjustment = 0
            if let tapeObserver {
                let priorWeight = 10_000.0 / (15 * 15)
                let broad = Double(Evaluation.grade(athlete, observer: tapeObserver))
                let prior = rating == .speed ? max(30, broad + athlete.position.typicalSpeedAdjustment) : broad
                if prior < broad {
                    // Let the observed movement support an exception to the positional norm.
                    // More measured reps leave less of the band dependent on that norm.
                    let observedDifference = weighted / total - prior
                    let possibleDifference = min(broad - prior, max(prior - broad, observedDifference))
                    movementRangeAdjustment = Int((possibleDifference * priorWeight / (total + priorWeight)).rounded())
                }
                weighted += prior * priorWeight
                total += priorWeight
            }
            let center = min(99, max(25, Int((weighted / total).rounded())))
            let radius = max(3, Int((12 / sqrt(total / 100)).rounded()))
            return ScoutedRating(id: rating.rawValue, label: label, low: max(25, center - radius + min(0, movementRangeAdjustment)),
                                 high: min(99, center + radius + max(0, movementRangeAdjustment)), evidence: sources.joined(separator: " + "))
        }
    }
}
