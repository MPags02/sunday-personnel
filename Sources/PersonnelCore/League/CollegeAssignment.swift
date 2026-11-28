import Foundation

/// One college season, shared by every club. The two technique cues can succeed
/// independently of the assignment result (e.g. a strong throw off target).
public struct CollegeAssignment: Codable, Equatable {
    public let roleName, unit: String
    public let reps: Int
    let wins, primaryWins, supportingWins: Int

    public var inventory: String { "\(reps) \(unit) on film" }

    static func chart(_ role: PlayerRole, for player: Athlete, reps: Int, unit: String, random: inout RandomSource) -> Self {
        func probability(_ grade: Double, benchmark: Double) -> Double {
            let odds = benchmark / (1 - benchmark) * exp((grade - 66) / 24)
            return odds / (1 + odds)
        }
        let skill = role.collegeSkills(player)
        let performance = probability(Double(role.estimate(player, baseline: player.grade)), benchmark: role.collegeBenchmark)
        let first = probability(skill.0, benchmark: 0.6), second = probability(skill.1, benchmark: 0.6)
        var wins = 0, primary = 0, supporting = 0
        for _ in 0..<reps {
            let play = random.unit()
            if play < performance { wins += 1 }
            // Some opponents challenge the whole assignment. Others expose one part of it.
            if (random.unit() < 0.5 ? play : random.unit()) < first { primary += 1 }
            if (random.unit() < 0.5 ? play : random.unit()) < second { supporting += 1 }
        }
        return Self(roleName: role.name, unit: unit, reps: reps, wins: wins, primaryWins: primary, supportingWins: supporting)
    }

    struct Reading: Codable, Equatable {
        let center, variance: Double
        func combined(with prior: Reading) -> Reading {
            let share = prior.variance / (prior.variance + variance)
            return Reading(center: prior.center + share * (center - prior.center), variance: variance * share)
        }
    }

    func reading(role: PlayerRole, skill: PersonnelSkill? = nil, staff: Int, observer: Int, playerID: Int) -> Reading {
        let successes: Int, benchmark: Double
        if let skill {
            successes = role.contribution(of: skill) == 0.6 ? primaryWins : supportingWins
            benchmark = 0.6
        } else { successes = wins; benchmark = role.collegeBenchmark }
        // Half a rep on each side keeps a perfect or winless sample finite.
        let rate = (Double(successes) + 0.5) / Double(reps + 1)
        let sampling = 576 / (Double(max(1, reps)) * rate * (1 - rate))
        let interpretation = 550 / Double(max(75, staff))
        var reader = RandomSource(seed: UInt64(playerID) &* 31_337 &+ UInt64(observer + 1) &* 7919
                                  &+ UInt64((skill?.rawValue ?? 7) + 1) &* 401)
        let impression = (reader.unit() - reader.unit()) * interpretation * 2
        let center = 66 + 24 * log(rate / (1 - rate) * (1 - benchmark) / benchmark) + impression
        return Reading(center: center, variance: sampling + interpretation * interpretation)
    }

    func finding(role: PlayerRole, position: Position) -> String {
        let outcome = position == .k ? "made" : "graded as wins"
        let count = "\(reps) \(unit), \(wins) \(outcome)."
        if reps < 12 { return count + " Too few examples to establish how consistently he can do this job." }
        let cues = PersonnelSkill.report(at: position).compactMap { skill, label -> String? in
            let share = role.contribution(of: skill)
            guard share > 0 else { return nil }
            return "\(label) held up on \(share == 0.60 ? primaryWins : supportingWins)/\(reps)."
        }
        return ([count] + cues).joined(separator: " ")
    }
}

public struct DraftRoleProjection: Codable, Equatable {
    public let year, low, high: Int
    public let role: String
    public var passingOutlook: String?
    public var summary: String { "\(year) draft-night projection · \(role) \(low)–\(high)" }
}

public extension Prospect {
    func assignment(for role: PlayerRole) -> CollegeAssignment? {
        collegeAssignments?.first { $0.roleName == role.name }
    }

    var originalScoutingNotes: [String] {
        var notes = [collegeNote]
        if let call = selectionProjection {
            notes.append(call.summary)
            if let outlook = call.passingOutlook { notes.append(outlook) }
        } else if let boardRole {
            notes.append("Our board role · \(boardRole)")
        }
        notes += (collegeAssignments ?? []).map { "\($0.roleName) · \($0.inventory)" }
        if let note = selectionRationale { notes.append("Draft-day note · " + note) }
        if let question = openQuestion { notes.append("Question from draft night · " + question) }
        notes += visits.map { "\($0.roleName ?? $0.method.rawValue) · \($0.source) · \($0.year), Week \($0.week)\n\($0.finding)" }
        return notes
    }
}

public extension Career {
    func rookieWorkload(for prospect: Prospect) -> String? {
        guard let draftYear = prospect.selectionProjection?.year else { return nil }
        let completed = playerHistory?[prospect.id]?.first { $0.year == draftYear }
        guard completed != nil || (year == draftYear && week > 1) else { return nil }
        let line = completed?.line ?? statistics[prospect.id] ?? PlayerLine()
        let reps = DevelopmentWork.assignment(prospect.athlete.position, line)
        var details = ["\(line.snaps) snaps"]
        if let special = line.specialSnaps, special > 0 { details.append("\(special) on special teams") }
        if reps.count > 0 { details.append("\(reps.count) \(reps.description)") }
        details += line.film?.assignments?.summary ?? []
        if prospect.athlete.position == .qb, let film = line.film, line.attempts > 0 {
            details.append("\(film.deepAttempts) downfield throws")
        }
        let when = completed != nil || week > 18 ? "regular season" : "through Week \(min(18, week - 1))"
        return "\(draftYear) rookie workload \(when) · " + details.joined(separator: " · ")
    }
}

extension Prospect {
    /// Prior and sampling variances are on the same 25–99 scouting scale.
    /// Only the skills actually measured in a visit can shift this prior.
    func initialRoleReading(_ role: PlayerRole, observer: Int, professionalReps: Int = 0,
                            measurements: [ScoutedRating] = []) -> CollegeAssignment.Reading {
        let base = Double(Evaluation.grade(athlete, observer: observer, evidence: professionalReps))
        var grade = base + role.tendencyFit(athlete)
        var measured = 0.0
        for rating in measurements {
            guard let low = rating.low, let high = rating.high, let skill = PersonnelSkill(rawValue: rating.id) else { continue }
            let precision = 1 / (1 + pow(Double(high - low) / 34, 2))
            let share = role.contribution(of: skill) * precision
            grade += 0.70 * share * (Double(low + high) / 2 - base)
            measured += share
        }
        let deviation = 7.5 - 2.8 * measured
        return .init(center: grade, variance: deviation * deviation)
    }

    func collegeProjection(_ role: PlayerRole, observer: Int, professionalReps: Int) -> ScoutingEstimate {
        let testing = visits.filter { $0.method != .film }
        let ratings = testing.isEmpty ? [] : individualRatings(observer: observer, using: testing)
        let prior = initialRoleReading(role, observer: observer, professionalReps: professionalReps, measurements: ratings)
        let film = visits.first { $0.roleName == role.name && $0.method == .film }?.filmReading
        let report = film?.combined(with: prior) ?? prior
        return ScoutingEstimate(midpoint: max(25, min(99, Int(report.center.rounded()))),
                                uncertainty: max(2, Int(ceil(1.5 * sqrt(report.variance)))))
    }
}
