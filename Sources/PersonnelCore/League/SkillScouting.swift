import Foundation

public struct ScoutedRating: Identifiable, Encodable {
    public let id: Int
    public let label: String
    public let low, high: Int?
    public let evidence: String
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

public extension Prospect {
    /// Reconstruct the file using only visits already earned. Reading it never advances the career RNG.
    func individualRatings(observer: Int) -> [ScoutedRating] {
        individualRatings(observer: observer, using: visits)
    }
}

extension Prospect {
    func individualRatings(observer: Int, using visits: [ScoutVisit]) -> [ScoutedRating] {
        let roles = PlayerRole.options(at: athlete.position)
        return PersonnelSkill.report(at: athlete.position).map { rating, label in
            var total = 0.0, weighted = 0.0
            var sources: [String] = []
            for visit in visits {
                let relevance: Double, source: String, salt: Int
                switch visit.method {
                case .film:
                    if let i = roles.firstIndex(where: { $0.name == visit.roleName }) {
                        relevance = roles[i].filmWeight(for: rating.key)
                        source = roles[i].name + " film"
                        salt = i + 1
                        if let file = assignment(for: roles[i]) {
                            guard relevance > 0, file.reps > 0 else { continue }
                            let read = file.reading(role: roles[i], skill: rating, staff: visit.weight ?? 160,
                                                    observer: visit.observingClub ?? observer, playerID: id)
                            let weight = 10_000 * relevance / read.variance
                            weighted += read.center * weight
                            total += weight
                            sources.append(source + " (\(file.reps) reps)")
                            continue
                        }
                    } else {
                        // Early saves could file film without an assigned role.
                        relevance = rating == .technique ? 0.5 : 0
                        source = "Game film"
                        salt = 0
                    }
                case .workout:
                    relevance = rating.workoutWeight
                    source = "Position workout"
                    salt = 20
                case .interview:
                    relevance = rating == .awareness ? 1 : 0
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
                else if let role = roles.first(where: { $0.filmWeight(for: rating.key) > 0 }) {
                    hint = "Study " + role.name.lowercased() + " film"
                } else { hint = "No evidence on file" }
                return ScoutedRating(id: rating.rawValue, label: label, low: nil, high: nil, evidence: hint)
            }
            // A tiny college sample is anchored by the broad personnel file.
            // Workouts and legacy reports retain their original standalone estimates.
            if collegeAssignments != nil, let filing = visits.first(where: { visit in
                visit.method == .film && roles.contains { $0.name == visit.roleName && $0.filmWeight(for: rating.key) > 0 }
            }) {
                let priorWeight = 10_000.0 / (15 * 15)
                weighted += Double(Evaluation.grade(athlete, observer: filing.observingClub ?? observer)) * priorWeight
                total += priorWeight
            }
            let center = min(99, max(25, Int((weighted / total).rounded())))
            let radius = max(3, Int((12 / sqrt(total / 100)).rounded()))
            return ScoutedRating(id: rating.rawValue, label: label, low: max(25, center - radius),
                                 high: min(99, center + radius), evidence: sources.joined(separator: " + "))
        }
    }
}
