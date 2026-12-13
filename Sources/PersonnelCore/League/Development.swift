import Foundation

struct TrainingAttendance: Equatable, Codable {
    let year: Int
    var observedWeeks = 0
    var unsignedWeeks: [Int: Int] = [:]
    // Each club keeps its own observations. Earlier saves did not chart healthy practice attendance.
    var healthyWeeksByClub: [Int: [Int: Int]]?

    mutating func record(_ freeAgents: [Athlete], waivers: [WaiverPlayer]) {
        observedWeeks += 1
        for player in freeAgents { unsignedWeeks[player.id, default: 0] += 1 }
        for player in waivers { unsignedWeeks[player.id, default: 0] += 1 }
    }

    mutating func recordPractices(for club: GameClub, practiceSquad: [Athlete]) {
        if healthyWeeksByClub == nil { healthyWeeksByClub = [:] }
        for group in [club.players, practiceSquad] {
            for player in group where player.weeksOut == 0 {
                healthyWeeksByClub?[club.id, default: [:]][player.id, default: 0] += 1
            }
        }
    }

    func note(for player: Int) -> String? {
        guard let away = unsignedWeeks[player] else { return nil }
        return "Spent \(away) of \(observedWeeks) recorded regular-season \(observedWeeks == 1 ? "week" : "weeks") between teams in \(year)."
    }

    /// A career resumed partway through its regular season has only a partial attendance record.
    static func shareAway(_ attendance: Self?, player: Athlete, line: PlayerLine, signed: Bool) -> Double {
        let observed = attendance?.observedWeeks ?? 0
        let away = attendance?.unsignedWeeks[player.id] ?? 0
        let fullLoad = [.k, .p].contains(player.position) ? 100.0 : 600.0
        let unobservedShare = signed ? 0 : max(0, 1 - Double(line.snaps) / fullLoad)
        return (Double(away) + Double(18 - observed) * unobservedShare) / 18
    }
}

/// The source and evidence for an offseason evaluation stay with the player.
/// Store observed directions of change without exposing the underlying ratings.
public struct DevelopmentReview: Equatable, Codable {
    let club: Int
    let coach, role: String
    let practiceSquad, recovering: Bool
    var gain, loss: PersonnelSkill?
    let clubReps: Int
    var waitsLonger: Bool?
    var teachingSummary: String?
    var fieldPractice: ClubPracticeWeeks?
    /// The veteran who mentored this player during the season. Older saves recorded none.
    var mentor: String?

    /// The largest change in each direction that the club's staff would notice over the period.
    static func observedChange(from before: Skills, to after: Skills, at position: Position,
                               recovering: Bool, clubReps: Int) -> (gain: PersonnelSkill?, loss: PersonnelSkill?) {
        let tracked = PersonnelSkill.report(at: position).map { skill, _ in (skill, after[keyPath: skill.key] - before[keyPath: skill.key]) }
        let threshold = recovering || clubReps < 80 ? 1.75 : 1.0
        let gain = tracked.filter { $0.1 >= threshold }.max { $0.1 < $1.1 }?.0
        let loss = tracked.filter { $0.1 <= -threshold }.min { $0.1 < $1.1 }?.0
        return (gain, loss)
    }

    /// Show only the season's work in the review. Offseason preparation and physical aging show at camp (#267).
    mutating func observeSeasonWork(from before: Skills, to after: Skills, at position: Position) {
        (gain, loss) = Self.observedChange(from: before, to: after, at: position, recovering: recovering, clubReps: clubReps)
    }

    public func observations(at position: Position, observer: Int?) -> [String] {
        guard observer == club else { return [] }
        let names = Dictionary(uniqueKeysWithValues: PersonnelSkill.report(at: position))
        var findings: [String] = []
        if let gain, let name = names[gain] { findings.append("Improved · \(name)") }
        if let loss, let name = names[loss] { findings.append("Declined · \(name)") }
        if let waitsLonger {
            findings.append(waitsLonger ? "Pocket timing · Gives the second route more time" : "Pocket timing · Gets the ball out sooner when the first read is covered")
        }
        if findings.isEmpty { findings.append("No clear change observed") }
        return findings
    }

    private func assignmentEvidence(for season: PlayerSeason, at position: Position) -> String? {
        if position == .lb, role == PlayerRole.runFit.name { return season.line.linebackerContactEvidence }
        if [.ot, .og, .c].contains(position), role == "Movement blocker" { return season.line.movementBlockingEvidence }
        if position == .wr, let receiver = ReceiverGroundWork(season.line).seasonFilm { return receiver }
        let reps = DevelopmentWork.assignment(position, season.line)
        return reps.count > 0 ? "\(reps.count) \(reps.description) on season film." : nil
    }

    public func findings(for season: PlayerSeason, at position: Position, observer: Int?) -> [String] {
        let findings = observations(at: position, observer: observer)
        if !findings.isEmpty { return findings }
        return [assignmentEvidence(for: season, at: position) ?? "\(season.line.snaps) regular-season snaps."]
    }

    public func evidence(for season: PlayerSeason, at position: Position, observer: Int?) -> [String] {
        let line = season.line
        var notes: [String] = []
        if observer == club {
            notes.append(teachingSummary ?? "\(coach) · \(role.lowercased())")
            if let sample = (season.splits?[club] ?? (season.club == club && season.splits == nil ? line : nil))?.film?.assignments?.progressions?.timing {
                notes.append("Club film · " + sample.summary)
            }
            if let mentor { notes.append("Mentor · \(mentor)") }
            if recovering { notes.append("Rehab · Limited practice at season’s end") }
            else if clubReps == 0 && ![.k, .p].contains(position) {
                notes.append(fieldPractice?.healthy == 0 ? "Evaluation · Meetings" : "Evaluation · Practice and meetings")
            }
            if let fieldPractice {
                notes.append("Club field practice · Available \(fieldPractice.healthy)/\(fieldPractice.attached) weeks")
            }
            if let sample = assignmentEvidence(for: season, at: position) { notes.append(sample) }
        }
        if let teams = line.specialSnaps, teams > 0 {
            notes.append("\(teams) of \(line.snaps) snaps came on special teams.")
        } else if line.snaps == 0 && practiceSquad {
            notes.append("Practice squad · No regular-season snaps")
        }
        let roleSample = role == "Movement blocker" ? line.movementBlockingEvidence : nil
        var duties = line.film?.assignments
        if position == .wr, var known = duties {
            let work = ReceiverGroundWork(line)
            if work.hasGroundReps, known.carries == work.handoffs, known.runsFaced == 0, known.wideZone == 0 {
                // The receiver's film line already names these carries and blocks. Keep the route/coverage detail.
                known.carries = 0
                known.blocks = 0
                duties = known
            }
        }
        notes += (duties?.summary ?? []).filter { $0 != roleSample }
        return notes
    }

    /// The season's development review as plain label and figure rows, for a table on the player's file.
    /// The club that coached him sees what changed and who taught him; everyone sees his playing time.
    public func summaryRows(for season: PlayerSeason, at position: Position, observer: Int?) -> [(label: String, value: String)] {
        let line = season.line
        var rows: [(label: String, value: String)] = []
        let own = observer == club
        if own {
            let names = Dictionary(uniqueKeysWithValues: PersonnelSkill.report(at: position))
            let improved = gain.flatMap { names[$0] }, declined = loss.flatMap { names[$0] }
            if let improved { rows.append(("Improved", improved)) }
            if let declined { rows.append(("Declined", declined)) }
            if improved == nil && declined == nil { rows.append(("Change", "None clear")) }
            rows.append(("Coach", coach))
            rows.append(("Mentor", mentor ?? "None"))
        }
        let special = line.specialSnaps ?? 0
        rows.append(("Snaps", String(max(0, line.snaps - special))))
        if special > 0 { rows.append(("Special teams snaps", String(special))) }
        if own, let fieldPractice {
            rows.append(("Weeks healthy", "\(fieldPractice.healthy) of \(fieldPractice.attached)"))
        }
        if recovering { rows.append(("Status", "Rehab")) }
        else if practiceSquad && line.snaps == 0 { rows.append(("Status", "Practice squad")) }
        return rows
    }

    public func notes(for season: PlayerSeason, at position: Position, observer: Int?) -> [String] {
        findings(for: season, at: position, observer: observer) + evidence(for: season, at: position, observer: observer)
    }
}

public extension PlayerSeason {
    func developmentNotes(at position: Position, observer: Int?) -> [String] {
        development?.notes(for: self, at: position, observer: observer) ?? []
    }
}

/// A receiver may handle or block a handoff without being assigned a route or target.
struct ReceiverGroundWork {
    let first, second, jet, other, blocks: Int
    var routes: Int { first + second }
    var handoffs: Int { jet + other }
    var hasGroundReps: Bool { handoffs + blocks > 0 }

    init(_ line: PlayerLine) {
        let duties = line.film?.assignments, rush = line.rushUsage
        first = line.film?.firstReads ?? 0
        second = duties?.secondRoutes?.reads ?? 0
        jet = rush?.receiverSweeps?.carries ?? 0
        other = max(0, (rush?.runs[.handoff]?.carries ?? 0) - jet) + (rush?.runs[.optionGive]?.carries ?? 0)
        blocks = duties?.blocks ?? 0
    }

    var seasonFilm: String? {
        guard hasGroundReps else { return nil }
        var facts = [String]()
        if first > 0 { facts.append("\(first) first-read \(first == 1 ? "route" : "routes")") }
        if second > 0 { facts.append("\(second) second-read \(second == 1 ? "route" : "routes")") }
        if jet > 0 { facts.append("\(jet) jet \(jet == 1 ? "handoff" : "handoffs")") }
        if other > 0 {
            let label = jet > 0 ? "additional " : ""
            facts.append("\(other) \(label)\(other == 1 ? "handoff" : "handoffs")")
        }
        if blocks > 0 { facts.append("\(blocks) run \(blocks == 1 ? "block" : "blocks")") }
        return "Season film · " + facts.joined(separator: " · ")
    }
}

enum DevelopmentWork {
    /// `standing` is the public read of the player, and `fieldSnaps` his plays from scrimmage last season (kicks and
    /// punts for a specialist). His true overall never enters.
    ///
    /// Retirement follows decline and lost jobs (#567). Age alone only wears on a veteran once the league stops
    /// giving him work: a regular the league still rates as a starter almost always plays on, a veteran who sat
    /// behind someone and reads as a fringe player goes sooner, and time between jobs counts as before. Past 35
    /// (39 for a quarterback, kicker or punter) the years themselves start to tell, whatever his standing.
    static func retirementChance(_ player: Athlete, shareAway: Double, fieldSnaps: Int, standing: @autoclosure () -> Int) -> Double {
        let laterPeak = [.qb, .k, .p].contains(player.position) ? 4 : 0
        if player.age > 40 + laterPeak { return 1 }
        let read = player.age > 27 ? standing() : 0
        let role = min(1, Double(max(0, fieldSnaps)) / ([.k, .p].contains(player.position) ? 100 : 600))
        let rated = min(1, max(0, Double(read - holdsNoJob) / Double(holdsAJob - holdsNoJob)))
        // How firmly he holds a real job: a full season of work, read as a clear starter.
        let hold = role * rated
        let ageChance = Double(max(0, player.age - 31 - laterPeak)) * 0.06 * (1 - starterStaysOn * hold)
        let lateCareer = Double(max(0, player.age - 35 - laterPeak)) * 0.06 * starterStaysOn * hold
        let longWait = Double(max(0, player.age - 29 - laterPeak)) * 0.045
        let fringe = player.age > 27 ? min(0.6, Double(max(0, 55 - read)) * 0.04) : 0
        // A season on the bench counts as part of a season between jobs, unless the league still rates him a starter:
        // a good player who missed the year has a job to come back to.
        let idle = max(shareAway, benchedShare * (1 - role) * (1 - rated))
        return 1 - (1 - min(1, ageChance + lateCareer)) * (1 - min(1, idle * (longWait + fringe)))
    }
    /// The public reads between which a regular goes from a replaceable veteran to a clear starter.
    static let holdsNoJob = 62, holdsAJob = 80
    /// How much of the age term a full-time clear starter sets aside.
    static let starterStaysOn = 0.9
    /// A full season on a roster without playing wears on a veteran this much of a season out of the league.
    static let benchedShare = 0.5

    static func assignment(_ position: Position, _ line: PlayerLine) -> (count: Int, description: String) {
        let film = line.film ?? FilmCounts()
        switch position {
        case .qb: return (line.attempts + line.sacksTaken, "pass attempts and sacks")
        case .wr:
            let work = ReceiverGroundWork(line)
            if work.hasGroundReps { return (work.routes + work.handoffs + work.blocks, "recorded receiver assignments") }
            if let second = film.assignments?.secondRoutes { return (film.firstReads + second.reads, "first- and second-read routes") }
            return (film.firstReads, "first-read routes")
        case .te:
            let second = film.assignments?.secondRoutes?.reads ?? 0
            let reads = film.firstReads + second
            let routes = second > 0 ? "first- and second-read routes" : "first-read routes"
            if let count = film.assignments?.pickups?.sets { return (reads + count, routes + " and protection pickups") }
            return (reads, routes)
        case .rb:
            if let count = film.assignments?.pickups?.sets { return (line.rushes + line.targets + count, "carries, targets and protection pickups") }
            return (line.rushes + line.targets, "carries and targets")
        case .ot,.og,.c: return (film.passBlocks, "charted pass blocks")
        case .edge,.dt: return (film.rushOpportunities ?? 0, "charted pass rushes")
        case .cb,.s,.lb:
            let count = (film.coverageReads ?? 0) + (film.assignments?.secondCoverage?.reads ?? 0) + (film.assignments?.checkdowns?.targets ?? 0)
            return (count, count == 1 ? "charted coverage assignment" : "charted coverage assignments")
        case .k: return (line.fieldGoalAttempts, "field goal attempts")
        case .p: return (line.punting?.punts ?? 0, "punts")
        }
    }

    @discardableResult
    static func train(_ player: inout Athlete, season: PlayerLine, local: PlayerLine, plan: StaffPlan?,
                      coach: StaffMember?, instruction: PlayerInstruction? = nil,
                      shareAway: Double, recovering: Bool, fieldPractice: SeasonFieldPractice? = nil, clubLines: [Int: PlayerLine]? = nil,
                      mentor: Double = 0, preparationOverride: Double? = nil, physicalAging: Bool = true,
                      random: inout RandomSource) -> Int {
        let before = player.skills, pos = player.position
        let role = plan.map { PlayerRole.preferred(at: pos, in: $0) }
        let teams = season.specialSnaps ?? 0
        let specialist = pos == .k || pos == .p
        let fieldReps = max(0, season.snaps - teams)
        let ownReps = local.positionSnaps(at: pos)
        let workload = min(1, Double(specialist ? teams : fieldReps) / (specialist ? 100 : 600))
        func assignmentWork(_ line: PlayerLine) -> Double {
            CoachedRoleWork(line, at: pos).weight(at: pos)
        }
        let roleWork = min(1, assignmentWork(local))
        // Use each employer's film for the role that club actually taught.
        // Multiplying all reps by the final staff's scheme would credit the wrong drills.
        var splitWork: [(work: Double, teachers: PlayerInstruction)] = []
        if let clubLines, let instruction, instruction.earlierWeeks == 0,
           Set(instruction.terms.map { $0.staff.club }).count > 1 {
            for club in clubLines.keys.sorted() {
                let teachers = instruction.terms.filter { $0.staff.club == club }
                guard !teachers.isEmpty else { continue }
                let work = assignmentWork(clubLines[club]!)
                if work > 0 { splitWork.append((work, PlayerInstruction(terms: teachers, earlierWeeks: 0))) }
            }
        }
        let totalSplitWork = splitWork.reduce(0) { $0 + $1.work }
        let strength: (ClubInstruction) -> Double = { staff in
            Double((staff.teaching ?? 65) + (staff.specialty == pos ? 7 : 0)) / 65
        }
        let teaching = instruction?.average(strength) ?? Double((coach?.teaching ?? 65) + (coach?.specialty == pos ? 7 : 0)) / 65
        let rehabPracticeAccess = 0.55
        let practiceAccess = recovering ? rehabPracticeAccess : 1.0
        // The draw is always taken so a season-work estimate (see `CampWork`) keeps the same later draws.
        let drawnPreparation = random.unit()
        let preparation = preparationOverride ?? drawnPreparation
        // With a ceiling, a young player's growth comes from closing his own room below.
        // Practice then maintains skills at every age, as it already does for veterans.
        let ceiling = player.ceiling
        let youth = ceiling == nil && player.age < 27
        let clubWork = (youth ? 1.6 + workload * 2.6 : 0.9) * preparation * teaching
        let individualWork = (youth ? 1.6 : 1.0) * preparation * practiceAccess - 0.55
        // The existing spring rehab reduction already covers field drills. For a
        // cleared player, discount only the club's baseline drills, never his game work.
        let missedDrills = recovering ? 0 : (fieldPractice?.missedShare ?? 0) * (1 - rehabPracticeAccess)
        let unearned = (youth ? 1.6 : 0.9) * preparation * teaching * missedDrills
        let practice = (clubWork * practiceAccess - unearned) * (1 - shareAway) + individualWork * shareAway
        let laterPeak = specialist || pos == .qb ? 4 : 0
        let luck = random.unit()
        // With a ceiling, age lowers the ceiling itself (see `Aging`). Older saves keep the earlier decline until they have one.
        let decline = ceiling == nil ? Double(max(0, player.age - 27 - laterPeak / 2)) * (0.12 + luck * 0.35) : 0
        var aging = Aging.skillLosses(age: player.age, position: pos, luck: luck, longevity: Aging.longevity(of: player))
        if !physicalAging { for skill in CampWork.physicalSkills { aging[keyPath: skill.key] = 0 } }
        var agedCeiling = ceiling
        // Coaching and the role his scheme gives him set how much of his ceiling he can reach here (#331).
        let reachQuality: Double? = player.ceilingAllowsForSituation != true ? nil : ceiling.map { top in
            let snapshot = player
            let fitIn: (StaffPlan) -> Double = {
                DevelopmentReach.fit(of: snapshot, ceiling: top, in: PlayerRole.preferred(at: pos, in: $0))
            }
            let fit = instruction?.gameWorkAverage(at: pos) { staff in staff.plan.map(fitIn) ?? 0.5 } ?? plan.map(fitIn) ?? 0.5
            return DevelopmentReach.quality(coaching: DevelopmentReach.coachingQuality(teaching: teaching), fit: fit)
        }
        let reads = (workload * 1.5 + random.unit() * (1 - 0.8 * shareAway)) * practiceAccess
        let receiverWork = pos == .wr ? ReceiverGroundWork(season) : nil
        let carries = pos == .rb ? season.rushes : receiverWork?.handoffs ?? 0
        let catchWork = min(1, Double(season.targets + carries) / 60)
        let blockingPractice = min(1, Double(receiverWork?.blocks ?? 0) / 180) * teaching * preparation * practiceAccess
        let conditioning = min(1, Double(fieldReps + teams) / 500)
        let individualConditioning = (preparation * practiceAccess - 0.7) * 2 * shareAway
        // With a ceiling, age lowers the ceiling itself, the back's included (see `Aging`). The earlier backfield wear
        // applies only until he has one, as `decline` does, so a back is not aged twice.
        let physicalLoss = pos == .rb && ceiling == nil ? BackfieldDevelopment(player).physicalLoss : 0
        let changes: [(PersonnelSkill, Double)] = [
            (.technique, practice - decline), (.awareness, reads),
            (.power, practice * 0.4 - decline - 0.30 * physicalLoss + blockingPractice),
            (.speed, practice * 0.3 - decline * 1.4 - 0.45 * physicalLoss),
            (.hands, practice * 0.25 + catchWork * teaching * practiceAccess - decline * 0.24),
            (.stamina, practice * 0.25 + conditioning * 0.7 + individualConditioning - decline * 0.85 - physicalLoss)
        ]
        for (skill, change) in changes {
            let roleStrength: (ClubInstruction) -> Double = { staff in
                let weight = staff.plan.map { PlayerRole.preferred(at: pos, in: $0).filmWeight(for: skill.key) } ?? 0
                return weight * strength(staff)
            }
            let roleDrills: Double
            if totalSplitWork > 0 {
                let weightedWork = splitWork.reduce(0) { $0 + $1.work * $1.teachers.gameWorkAverage(at: pos, roleStrength) }
                roleDrills = weightedWork / max(1, totalSplitWork) * practiceAccess
            } else {
                let weightedRole = instruction?.gameWorkAverage(at: pos, roleStrength) ?? (role?.filmWeight(for: skill.key) ?? 0) * teaching
                roleDrills = weightedRole * roleWork * practiceAccess
            }
            let floor = skill == .speed ? 25.0 : 30.0
            var next = before[keyPath: skill.key] + change + roleDrills
            if let ceiling {
                let loss = aging[keyPath: skill.key]
                let top = max(floor, ceiling[keyPath: skill.key] - loss), current = before[keyPath: skill.key]
                agedCeiling?[keyPath: skill.key] = top
                // Age takes its toll whether or not he ever reached his ceiling.
                next -= loss
                // The skills the coaches' role drills emphasize grow faster. Use the staff who taught him when known.
                let emphasis = instruction?.gameWorkAverage(at: pos) { staff in
                    staff.plan.map { PlayerRole.preferred(at: pos, in: $0).filmWeight(for: skill.key) } ?? 0
                } ?? role?.filmWeight(for: skill.key)
                let fit = emphasis.map { 0.8 + 0.4 * $0 } ?? 1
                let mentored = mentor * Self.mentorShare(skill)
                let rate = Self.growthRate(age: player.age, position: pos, workload: workload, teaching: teaching,
                                           preparation: preparation, practiceAccess: practiceAccess, shareAway: shareAway, mentor: mentored)
                let reach = top - (reachQuality.map { DevelopmentReach.shortfall(skill, ceiling: top, position: pos, quality: $0) } ?? 0)
                next += max(0, reach - current) * min(0.45, rate * fit)
                // Never past what he can reach here, and never past the ceiling. A skill already above it after an injury
                // or a move does not grow, and age takes its toll on it as it does on the ceiling.
                next = min(next, max(reach, current - loss))
            }
            player.skills[keyPath: skill.key] = min(99, max(min(before[keyPath: skill.key], floor), next))
        }
        player.ceiling = agedCeiling
        if pos == .qb, plan != nil || instruction != nil {
            func preference(_ scheme: StaffPlan) -> Double { [.spread, .protected].contains(scheme.offense) ? 0.74 : 0.31 }
            let vertical = player.style.vertical
            let direction = instruction?.passingSnapAverage { staff in
                staff.plan.map { (preference($0) - vertical) * strength(staff) } ?? 0
            } ?? plan.map { (preference($0) - vertical) * teaching } ?? 0
            player.style.vertical += direction * min(1, Double(ownReps) / 600) * 0.075
            if ownReps > 0, let film = local.film?.assignments?.progressions?.timing, film.reads >= 8 {
                // League calibration: clean windows minus reads cut short averages 0.20 per progression.
                let balance = (Double(film.cleanWindows - film.interrupted) - 0.20 * Double(film.reads)) / Double(film.reads + 32)
                let original = player.originalPocketPatience ?? player.style.patience
                player.originalPocketPatience = original
                let target = min(1, max(0, original + min(0.18, max(-0.18, 0.45 * balance))))
                let exposure = min(1, Double(film.reads) / 70)
                let learning = (player.age < 27 ? 0.46 : 0.28) * exposure * teaching * practiceAccess * (1 - shareAway)
                player.style.patience += (target - player.style.patience) * min(1, learning)
            }
        }
        return ownReps
    }

    /// The share of a skill's remaining room a player closes in one offseason, before his role's emphasis.
    /// Game work matters most; practice alone moves a player slowly; a good mentor helps most a player who sits.
    static func growthRate(age: Int, position: Position, workload: Double, teaching: Double, preparation: Double,
                           practiceAccess: Double, shareAway: Double, mentor: Double) -> Double {
        let decline = PlayerCeiling.declineAge(position)
        let fullLearning = decline - 4
        let ageFactor = age <= fullLearning ? 1 : max(0, Double(decline - age) / Double(decline - fullLearning))
        let practice = 0.06 * (1 - shareAway)
        let games = 0.26 * workload
        let mentoring = mentor * (1 - 0.5 * workload) * (1 - shareAway)
        return ageFactor * (practice + games + mentoring) * practiceAccess * teaching * (0.6 + 0.8 * preparation)
    }

    /// Mentors teach the mental and technical game far more than strength or speed.
    static func mentorShare(_ skill: PersonnelSkill) -> Double {
        switch skill {
        case .awareness, .technique: return 1
        case .hands: return 0.6
        default: return 0.25
        }
    }

    static func progress(_ player: inout Athlete, season: PlayerLine, local: PlayerLine, club: Int,
                         plan: StaffPlan?, coach: StaffMember?, instruction: PlayerInstruction? = nil,
                         onPracticeSquad: Bool, recovering: Bool,
                         shareAway: Double = 0, fieldPractice: SeasonFieldPractice? = nil, clubLines: [Int: PlayerLine]? = nil,
                         mentor: (name: String, boost: Double)? = nil,
                         preparationOverride: Double? = nil, physicalAging: Bool = true,
                         random: inout RandomSource) -> DevelopmentReview {
        let before = player.skills, pos = player.position, priorTiming = player.style.patience
        let ownReps = train(&player, season: season, local: local, plan: plan, coach: coach, instruction: instruction, shareAway: shareAway,
                            recovering: recovering, fieldPractice: fieldPractice, clubLines: clubLines, mentor: mentor?.boost ?? 0,
                            preparationOverride: preparationOverride, physicalAging: physicalAging, random: &random)
        let staff = instruction?.reportingStaff(at: club)
        let teachingClub = staff?.club ?? club
        let observedPlan = staff == nil ? plan : staff?.plan
        let role = instruction?.onlyPlayedRole(at: pos, club: teachingClub)
            ?? observedPlan.map { PlayerRole.preferred(at: pos, in: $0).name } ?? "Assignment uncharted"
        let teacher = (staff == nil ? coach?.name : staff?.name) ?? "Development staff"
        let (gain, loss) = DevelopmentReview.observedChange(from: before, to: player.skills, at: pos, recovering: recovering, clubReps: ownReps)
        let teachingSummary: String?
        if let instruction, instruction.earlierWeeks > 0 {
            let observed = instruction.sample(at: teachingClub, position: pos) ?? "\(teacher) · \(role.lowercased())"
            teachingSummary = observed + " · earlier training weeks uncharted"
        } else {
            teachingSummary = instruction?.sample(at: teachingClub, position: pos)
        }
        var review = DevelopmentReview(club: teachingClub, coach: teacher, role: role,
                                       practiceSquad: onPracticeSquad, recovering: recovering, gain: gain, loss: loss, clubReps: ownReps,
                                       waitsLonger: abs(player.style.patience - priorTiming) >= 0.015 ? player.style.patience > priorTiming : nil,
                                       teachingSummary: teachingSummary, fieldPractice: fieldPractice?.atReportingClub)
        review.mentor = mentor?.name
        return review
    }
}
