import Foundation

public struct RunningBackTape: Codable, Equatable {
    public struct Carries: Codable, Equatable {
        public private(set) var total = 0, pressed = 0
        mutating func add(_ read: RunRead) {
            total += 1
            if read.pressed { pressed += 1 }
        }
    }
    public private(set) var penetration = Carries(), developing = Carries(), open = Carries()

    init(prospect: Prospect, assignment: CollegeAssignment, zone: Bool) {
        // Fixed school-season blocking and a separate stream for the original college carries.
        let school = CollegeProgram.all.firstIndex { $0.name == prospect.school } ?? 0
        var line = RandomSource(seed: UInt64(school + 1) &* 7_919 &+ UInt64(prospect.id / 1000))
        let blocking = (line.unit() - line.unit()) * 0.22
        var film = RandomSource(seed: UInt64(prospect.id) &* 31_337 &+ UInt64(assignment.reps) &* 103 &+ (zone ? 1 : 2))
        for _ in 0..<assignment.reps {
            let read = RunRead(space: film.unit() + blocking, zone: zone, back: prospect.athlete, draw: film.unit())
            switch read.lane {
            case .penetration: penetration.add(read)
            case .developing: developing.add(read)
            case .open: open.add(read)
            }
        }
    }

    public var reads: [FilmFact] {
        func fact(_ label: String, _ carries: Carries, countPresses: Bool) -> FilmFact {
            let count = countPresses ? carries.pressed : carries.total - carries.pressed
            return FilmFact(label: label, value: carries.total > 0 ? "\(count)/\(carries.total)" : "No reps")
        }
        return [fact("Pressed a developing block", developing, countPresses: true),
                fact("Hit an open crease", open, countPresses: false),
                fact("Got downhill vs. penetration", penetration, countPresses: false)]
    }
    public var lines: [String] { reads.map(\.line) }

    /// Timing value above an average back facing these same blocks in the same concept.
    func timingGrade(zone: Bool) -> Double {
        func advantage(_ lane: RunRead.Lane, _ carries: Carries) -> Double {
            Double(carries.pressed) * lane.timingYards(pressed: true, zone: zone)
                + Double(carries.total - carries.pressed) * lane.timingYards(pressed: false, zone: zone)
        }
        let net = advantage(.developing, developing) + advantage(.open, open) + advantage(.penetration, penetration)
        return 8 * net / Double(12 + developing.total + open.total + penetration.total)
    }
}

/// One college season, shared by every club. The two technique cues can succeed
/// independently of the assignment result (e.g. a strong throw off target).
public struct CollegeAssignment: Codable, Equatable {
    public let roleName, unit: String
    public let reps: Int
    let wins, primaryWins, supportingWins: Int
    var linebackerRuns: LinebackerRunTape?
    var receiving: CollegeReceivingTape?
    var backfieldProtection: BackfieldProtectionTape?

    var chartsReceivingHands: Bool { roleName == "Possession receiver" || roleName == "Receiving tight end" }

    func skillSample(for skill: PersonnelSkill) -> (count: Int, unit: String) {
        if skill == .hands, chartsReceivingHands { return (receiving?.catchable ?? 0, "catchable throws") }
        if let linebackerRuns { return (linebackerRuns.contacts, "first contacts") }
        return (reps, "reps")
    }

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

    private func samplingVariance(successes: Int, count: Int) -> Double {
        let rate = (Double(successes) + 0.5) / Double(count + 1)
        return 576 / (Double(max(1, count)) * rate * (1 - rate))
    }

    /// A balanced chart of this size would still be less precise than the broad prior.
    /// A long stretch of losses or wins is evidence of a direction, even at the scale's limits.
    var limitedSoloSets: Bool {
        roleName == "Pass protector" && samplingVariance(successes: reps / 2, count: reps) > 7.5 * 7.5
    }

    func reading(role: PlayerRole, skill: PersonnelSkill? = nil, staff: Int, observer: Int, playerID: Int) -> Reading {
        let interpretation = 550 / Double(max(75, staff))
        var reader = RandomSource(seed: UInt64(playerID) &* 31_337 &+ UInt64(observer + 1) &* 7919
                                  &+ UInt64((skill?.rawValue ?? 7) + 1) &* 401)
        let impression = (reader.unit() - reader.unit()) * interpretation * 2
        if let backfieldProtection {
            let observation = backfieldProtection.reading
            return Reading(center: observation.center + impression, variance: observation.variance + interpretation * interpretation)
        }
        if let linebackerRuns {
            let measured = linebackerRuns.reading(recognitionOnly: skill == .awareness)
            return Reading(center: measured.center + impression, variance: measured.variance + interpretation * interpretation)
        }
        let successes: Int, benchmark: Double
        let count = skill.map { skillSample(for: $0).count } ?? reps
        guard count > 0 else { return Reading(center: 66, variance: 1_000_000) }
        if skill == .hands, let receiving, chartsReceivingHands {
            successes = receiving.catches
            benchmark = CollegeReceivingTape.neutralCatchRate
        } else if let skill {
            successes = role.contribution(of: skill) == 0.6 ? primaryWins : supportingWins
            benchmark = 0.6
        } else { successes = wins; benchmark = role.collegeBenchmark }
        // Half a rep on each side keeps a perfect or winless sample finite.
        let rate = (Double(successes) + 0.5) / Double(count + 1)
        let sampling = samplingVariance(successes: successes, count: count)
        let center = 66 + 24 * log(rate / (1 - rate) * (1 - benchmark) / benchmark) + impression
        return Reading(center: center, variance: sampling + interpretation * interpretation)
    }

    func finding(role: PlayerRole, position: Position) -> String {
        if let backfieldProtection { return backfieldProtection.finding }
        if let linebackerRuns { return linebackerRuns.finding(reps: reps) }
        if position == .rb {
            var lines = ["\(role.name) · \(wins)/\(reps) carries graded as wins"]
            if reps < 12 { lines.append("Small film sample") }
            else {
                lines += PersonnelSkill.report(at: position).compactMap { skill, label in
                    let share = role.contribution(of: skill)
                    guard share > 0 else { return nil }
                    return "\(label) held up · \(share == 0.60 ? primaryWins : supportingWins)/\(reps)"
                }
            }
            return lines.joined(separator: "\n")
        }
        let assignment = unit.prefix(1).uppercased() + unit.dropFirst()
        let count = "\(assignment) · \(wins)/\(reps) " + (position == .k ? "made" : "wins")
        if reps < 12 && !chartsReceivingHands { return count + "\nSmall film sample" }
        let cues = PersonnelSkill.report(at: position).compactMap { skill, label -> String? in
            let share = role.contribution(of: skill)
            guard share > 0 else { return nil }
            if skill == .hands, chartsReceivingHands {
                return "Catching · " + (receiving?.finding ?? "Catchable throws uncharted")
            }
            return "\(label) · \(share == 0.60 ? primaryWins : supportingWins)/\(reps)"
        }
        return ([count] + cues).joined(separator: "\n")
    }
}

public struct DraftRoleProjection: Codable, Equatable {
    public let year, low, high: Int
    public let role: String
    public var takeaway: String?
    public var takeawaySource: String?
    public var passingOutlook: String?
    public var summary: String { "\(year) draft-night projection · \(role) \(low)–\(high)" }
}

public extension Prospect {
    func assignment(for role: PlayerRole) -> CollegeAssignment? {
        collegeAssignments?.first { $0.roleName == role.name }
    }

    func filedRoleRange(observer: Int) -> String? {
        guard selectionProjection == nil, let boardRole,
              let role = PlayerRole.options(at: athlete.position).first(where: { $0.name == boardRole }) else { return nil }
        let observer = visits.last?.observingClub ?? observer
        let grade = scoutingEstimate(observer: observer, role: role)
        return "\(role.name) · \(grade.low)–\(grade.high)"
    }

    var filedBoardRole: String? {
        guard selectionProjection == nil, let boardRole else { return nil }
        let grade = visits.last?.observingClub.flatMap { filedRoleRange(observer: $0) }
        return "Our board role · " + (grade ?? boardRole)
    }

    var originalScoutingNotes: [String] {
        var notes: [String] = []
        if let draftTradeNote { notes.append(draftTradeNote) }
        if let call = selectionProjection {
            notes.append(call.summary)
            if let source = call.takeawaySource { notes.append("Draft-night source · " + source) }
            if let outlook = call.passingOutlook { notes.append(outlook) }
        } else if let filedBoardRole {
            notes.append(filedBoardRole)
        }
        notes.append(collegeNote)
        notes += (collegeAssignments ?? []).map { "\($0.roleName) · \($0.inventory)" }
        if let note = selectionRationale { notes.append("Draft-day note · " + note) }
        if let question = openQuestion { notes.append("Question from draft night · " + question) }
        notes += visits.map { "\($0.roleName ?? $0.method.rawValue) · \($0.source) · \($0.dateLabel)\n\($0.report)" }
        return notes
    }
}

public extension Career {
    func rookieWorkload(for prospect: Prospect) -> String? {
        guard let draftYear = prospect.collegeClassYear ?? prospect.selectionProjection?.year else { return nil }
        let completed = filedSeasons(for: prospect.id)?.first { $0.year == draftYear }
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
        let when = completed != nil || week >= firstPlayoffWeek ? "regular season" : "through Week \(min(regularSeasonWeeks, week - 1))"
        return "\(draftYear) rookie workload \(when) · " + details.joined(separator: " · ")
    }
}

extension Prospect {
    /// Prior and sampling variances are on the same 25–99 scouting scale.
    /// Only the skills actually measured in a visit can shift this prior.
    /// The staff's read before any film, from its scouting director. A sharper director's read errs less and is
    /// trusted more against the tape (#424); the default is the league's ordinary director.
    func initialRoleReading(_ role: PlayerRole, observer: Int, professionalReps: Int = 0,
                            measurements: [ScoutedRating] = [], scoutQuality: Int = 65) -> CollegeAssignment.Reading {
        let base = Double(Evaluation.grade(athlete, observer: observer, evidence: professionalReps, scoutQuality: scoutQuality))
        let read = roleRead(role, base: base, measurements: measurements)
        let sharpness = Evaluation.observationMargin(evidence: professionalReps, scoutQuality: scoutQuality)
            / Evaluation.observationMargin(evidence: professionalReps, scoutQuality: 65)
        let deviation = (7.5 - 2.8 * read.measured) * sharpness
        return .init(center: read.center, variance: deviation * deviation)
    }

    /// The club's role grade from its overall read: the prospect's observed tendencies (or a back's charted run
    /// timing) and each skill the club has measured, weighted by the role and by the measurement's precision.
    /// A skill the club has not measured moves nothing, so the read never uses a true skill.
    func roleRead(_ role: PlayerRole, base: Double, measurements: [ScoutedRating]) -> (center: Double, measured: Double) {
        let fit: Double
        if athlete.position == .rb {
            let timing = visits.first { $0.method == .film && $0.roleName == role.name }?.runTiming
            fit = timing?.timingGrade(zone: role.name == PlayerRole.options(at: .rb)[0].name) ?? 0
        } else { fit = role.tendencyFit(athlete) }
        var grade = base + fit
        var measured = 0.0
        let workout = role.protectionWorkout(at: athlete.position).filter { trait in
            measurements.contains { $0.id == trait.skill.rawValue && $0.low != nil && $0.high != nil }
        }
        let filmShare = 1 - workout.reduce(0) { $0 + $1.share }
        for rating in measurements {
            guard let low = rating.low, let high = rating.high, let skill = PersonnelSkill(rawValue: rating.id) else { continue }
            let precision = 1 / (1 + pow(Double(high - low) / 34, 2))
            let trait = workout.first { $0.skill == skill }
            let weight = trait?.share ?? role.contribution(of: skill) * filmShare
            let offset = trait?.offset ?? 0
            let share = weight * precision
            grade += 0.70 * share * (Double(low + high) / 2 + offset - base)
            measured += share
        }
        return (grade, measured)
    }

    func collegeProjection(_ role: PlayerRole, observer: Int, professionalReps: Int, scoutQuality: Int = 65) -> ScoutingEstimate {
        let testing = visits.filter { $0.method != .film }
        let ratings = testing.isEmpty ? [] : individualRatings(observer: observer, using: testing)
        let visit = visits.first { $0.roleName == role.name && $0.method == .film }
        // Preserve the prior carried by a filed film visit, including historical visits without a structured reading.
        let prior = initialRoleReading(role, observer: observer, professionalReps: professionalReps,
                                       measurements: ratings, scoutQuality: visit == nil ? scoutQuality : 65)
        let report = visit?.filmReading?.combined(with: prior) ?? prior
        return ScoutingEstimate(midpoint: max(25, min(99, Int(report.center.rounded()))),
                                uncertainty: max(2, Int(ceil(1.5 * sqrt(report.variance)))))
    }
}
