import Foundation

/// The source and evidence for an offseason evaluation stay with the player.
/// Store observed directions of change without exposing the underlying ratings.
public struct DevelopmentReview: Equatable, Codable {
    let club: Int
    let coach, role: String
    let practiceSquad, recovering: Bool
    let gain, loss: PersonnelSkill?
    let clubReps: Int

    public func notes(for season: PlayerSeason, at position: Position, observer: Int?) -> [String] {
        let line = season.line
        let evidence = DevelopmentWork.assignment(position, line)
        var notes: [String] = []
        if evidence.count > 0 { notes.append("\(evidence.count) \(evidence.description) on season film.") }
        notes += line.film?.assignments?.summary ?? []
        if let teams = line.specialSnaps, teams > 0 {
            notes.append("\(teams) of \(line.snaps) snaps came on special teams.")
        } else if line.snaps == 0 {
            notes.append(practiceSquad ? "Finished on the practice squad without a regular-season snap." : "No regular-season snaps recorded.")
        }
        guard observer == club else {
            if notes.isEmpty { notes.append("\(line.snaps) regular-season snaps.") }
            return notes
        }
        let names = Dictionary(uniqueKeysWithValues: PersonnelSkill.report(at: position))
        notes.append("\(coach) reviewed his work in the \(role.lowercased()) role.")
        if let gain, let name = names[gain] { notes.append("Improved in \(name.lowercased()).") }
        if let loss, let name = names[loss] { notes.append("Lost ground in \(name.lowercased()).") }
        if gain == nil && loss == nil { notes.append("The staff hasn't seen a clear change in a specific skill.") }
        if recovering { notes.append("Still recovering at season’s end. The staff had less practice work to evaluate.") }
        else if clubReps == 0 && [.k,.p].contains(position) == false {
            notes.append("The club’s evaluation rests on practice and meetings.")
        }
        return notes
    }
}

public extension PlayerSeason {
    func developmentNotes(at position: Position, observer: Int?) -> [String] {
        development?.notes(for: self, at: position, observer: observer) ?? []
    }
}

enum DevelopmentWork {
    static func assignment(_ position: Position, _ line: PlayerLine) -> (count: Int, description: String) {
        let film = line.film ?? FilmCounts()
        switch position {
        case .qb: return (line.attempts + line.sacksTaken, "pass attempts and sacks")
        case .wr,.te: return (film.firstReads, "first-read routes")
        case .rb: return (line.rushes + line.targets, "carries and targets")
        case .ot,.og,.c: return (film.passBlocks, "charted pass blocks")
        case .edge,.dt: return (film.rushOpportunities ?? 0, "charted pass rushes")
        case .cb,.s,.lb: return (film.coverageReads ?? 0, "charted coverage assignments")
        case .k: return (line.fieldGoalAttempts, "field goal attempts")
        case .p: return (line.punting?.punts ?? 0, "punts")
        }
    }

    static func progress(_ player: inout Athlete, season: PlayerLine, local: PlayerLine, club: Int,
                         plan: StaffPlan, coach: StaffMember?, onPracticeSquad: Bool, recovering: Bool,
                         random: inout RandomSource) -> DevelopmentReview {
        let before = player.skills, pos = player.position
        let role = PlayerRole.preferred(at: pos, in: plan)
        let teams = season.specialSnaps ?? 0
        let specialist = pos == .k || pos == .p
        let fieldReps = max(0, season.snaps - teams)
        let ownReps = specialist ? local.specialSnaps ?? 0 : max(0, local.snaps - (local.specialSnaps ?? 0))
        let workload = min(1, Double(specialist ? teams : fieldReps) / (specialist ? 100 : 600))
        let assignmentReps = assignment(pos, local).count
        let roleWork = specialist ? min(1, Double(ownReps) / 100)
            : min(1, Double(ownReps) / 900 + Double(assignmentReps) / 180)
        let teaching = Double((coach?.teaching ?? 65) + (coach?.specialty == pos ? 7 : 0)) / 65
        let practiceAccess = recovering ? 0.55 : 1.0
        let practice = (player.age < 27 ? 1.6 + workload * 2.6 : 0.9) * random.unit() * teaching * practiceAccess
        let laterPeak = specialist || pos == .qb ? 4 : 0
        let decline = Double(max(0, player.age - 27 - laterPeak / 2)) * (0.12 + random.unit() * 0.35)
        let reads = (workload * 1.5 + random.unit()) * practiceAccess
        let catchWork = min(1, Double(season.targets + (pos == .rb ? season.rushes : 0)) / 60)
        let conditioning = min(1, Double(fieldReps + teams) / 500)
        let changes: [(PersonnelSkill, Double)] = [
            (.technique, practice - decline), (.awareness, reads),
            (.power, practice * 0.4 - decline), (.speed, practice * 0.3 - decline * 1.4),
            (.hands, practice * 0.25 + catchWork * teaching * practiceAccess - decline * 0.24),
            (.stamina, practice * 0.25 + conditioning * 0.7 - decline * 0.85)
        ]
        for (skill, change) in changes {
            let roleDrills = role.filmWeight(for: skill.key) * roleWork * teaching * practiceAccess
            let floor = skill == .speed ? 25.0 : 30.0
            player.skills[keyPath: skill.key] = min(99, max(min(before[keyPath: skill.key], floor), before[keyPath: skill.key] + change + roleDrills))
        }
        if pos == .qb {
            let philosophy = [Attack.spread,.protected].contains(plan.offense) ? 0.74 : 0.31
            player.style.vertical += (philosophy - player.style.vertical) * min(1, Double(ownReps) / 600) * teaching * 0.075
        }
        let tracked = PersonnelSkill.report(at: pos).map { skill, _ in (skill, player.skills[keyPath: skill.key] - before[keyPath: skill.key]) }
        let threshold = recovering || ownReps < 80 ? 1.75 : 1.0
        let gain = tracked.filter { $0.1 >= threshold }.max { $0.1 < $1.1 }?.0
        let loss = tracked.filter { $0.1 <= -threshold }.min { $0.1 < $1.1 }?.0
        return DevelopmentReview(club: club, coach: coach?.name ?? "The development staff", role: role.name,
                                 practiceSquad: onPracticeSquad, recovering: recovering, gain: gain, loss: loss, clubReps: ownReps)
    }
}
