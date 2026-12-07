import Foundation

/// Small development steps during the regular season (#268).
///
/// At four regular-season checkpoints a player closes a little of the room below his hidden ceiling, driven by the same
/// inputs as the offseason pass: his snaps so far, his club's development coach, the role the coaches teach and a mentor.
/// Box-score production plays no part. Veterans past their position's aging onset fade a little late in the year.
/// These steps preview part of the year rather than adding to it: when the offseason opens, the in-season changes are
/// taken back and the year is computed from where the season started, so the yearly total is unchanged.
enum InSeasonDevelopment {
    static let checkpoints = [4, 8, 12, 16]
    static func checkpoints(for weeks: Int) -> [Int] {
        let standard = LeagueRules.standardSeasonWeeks
        return checkpoints.map { ($0 * weeks + standard / 2) / standard }
    }
    /// The share of a year's work-driven growth that shows during the season.
    static let seasonShare = 1.0 / 3
    /// The share of a year's physical aging that shows as a late-season fade, split over the last two checkpoints.
    static let fadeShare = 0.25

    /// One checkpoint's change for a player. `week` is the week just played.
    static func change(for player: Athlete, line: PlayerLine, week: Int, plan: StaffPlan, coach: StaffMember?,
                       mentor: Double, checkpointWeeks: [Int] = checkpoints) -> Skills {
        var change = Skills.zero
        guard let ceiling = player.ceiling, let checkpoint = checkpointWeeks.firstIndex(of: week) else { return change }
        let pos = player.position
        let specialist = pos == .k || pos == .p
        let teams = line.specialSnaps ?? 0
        let reps = specialist ? teams : max(0, line.snaps - teams)
        let fullLoad = (specialist ? 100.0 : 600.0) * Double(week) / Double(LeagueRules.standardSeasonWeeks)
        let workload = min(1, Double(reps) / fullLoad)
        let teaching = Double((coach?.teaching ?? 65) + (coach?.specialty == pos ? 7 : 0)) / 65
        let practiceAccess = player.weeksOut > 0 ? 0.55 : 1.0
        let role = PlayerRole.preferred(at: pos, in: plan)
        let reachQuality = player.ceilingAllowsForSituation != true ? 1 : DevelopmentReach.quality(coaching: DevelopmentReach.coachingQuality(teaching: teaching),
                                                    fit: DevelopmentReach.fit(of: player, ceiling: ceiling, in: role))
        let fade = checkpoint >= checkpointWeeks.count / 2
            ? Aging.skillLosses(age: player.age + 1, position: pos, luck: 0.5, longevity: Aging.longevity(of: player))
            : Skills.zero
        for skill in PersonnelSkill.allSkills {
            let fit = 0.8 + 0.4 * role.filmWeight(for: skill.key)
            let rate = DevelopmentWork.growthRate(age: player.age + 1, position: pos, workload: workload, teaching: teaching,
                                                  preparation: CampWork.ordinaryPreparation, practiceAccess: practiceAccess,
                                                  shareAway: 0, mentor: mentor * DevelopmentWork.mentorShare(skill))
            let current = player.skills[keyPath: skill.key]
            let top = ceiling[keyPath: skill.key]
            let room = max(0, top - DevelopmentReach.shortfall(skill, ceiling: top, position: pos, quality: reachQuality) - current)
            let gain = room * min(0.45, rate * fit) * seasonShare / Double(checkpoints.count)
            let loss = CampWork.physicalSkills.contains(skill) ? fade[keyPath: skill.key] * fadeShare / 2 : 0
            change[keyPath: skill.key] = gain - loss
        }
        return change
    }

    static func reason(for player: Athlete, change: Skills, line: PlayerLine, mentor: String?) -> String {
        let physical = CampWork.physicalSkills.reduce(0) { $0 + change[keyPath: $1.key] }
        if physical < 0, change.grade(at: player.position) < 0 { return "Wearing down late in the season at \(player.age)" }
        let teams = line.specialSnaps ?? 0
        let reps = [.k, .p].contains(player.position) ? teams : max(0, line.snaps - teams)
        if reps >= 150 { return "Learning on the field · \(reps) snaps so far" }
        if let mentor { return "Learning from \(mentor)" }
        return "Practice and meetings · \(reps) snaps so far"
    }
}

/// The GM's latest in-season development update: his own players' changes in true overall (#237, #239).
public struct DevelopmentUpdate: Codable, Equatable {
    public let year, week, club: Int
    public var players: [CampChange]
}

extension Career {
    public var developmentCheckpointWeeks: [Int] { InSeasonDevelopment.checkpoints(for: regularSeasonWeeks) }

    /// Run the development checkpoint after the week just played, if it is one.
    mutating func runDevelopmentCheckpoint(after played: Int) {
        let dates = developmentCheckpointWeeks
        guard dates.contains(played) else { return }
        var gains = inSeasonGains ?? [:]
        var own: [CampChange] = []
        let observer = userClub
        let stats = statistics
        for club in clubs.indices {
            let coach = staffMember(.development, club: club)
            let mentors = mentoring(on: clubs[club])
            let plan = clubs[club].plan
            var practice = market?.reserves?.practice[club] ?? []
            func step(_ player: inout Athlete) {
                let line = stats[player.id] ?? PlayerLine()
                let mentor = mentors[player.id]
                let change = InSeasonDevelopment.change(for: player, line: line, week: played, plan: plan, coach: coach,
                                                        mentor: mentor?.boost ?? 0, checkpointWeeks: dates)
                guard change != .zero else { return }
                let before = player.grade
                var applied = Skills.zero
                for skill in PersonnelSkill.allSkills {
                    let current = player.skills[keyPath: skill.key]
                    let next = min(99, max(0, current + change[keyPath: skill.key]))
                    player.skills[keyPath: skill.key] = next
                    applied[keyPath: skill.key] = next - current
                }
                var total = gains[player.id] ?? .zero
                for skill in PersonnelSkill.allSkills { total[keyPath: skill.key] += applied[keyPath: skill.key] }
                gains[player.id] = total
                guard club == observer, player.grade != before else { return }
                let name = mentor.map { "\($0.mentor.name) (\($0.mentor.position.rawValue), \($0.mentor.age))" }
                own.append(CampChange(playerID: player.id, name: player.name, position: player.position, age: player.age,
                                      before: before, after: player.grade,
                                      reason: InSeasonDevelopment.reason(for: player, change: applied, line: line, mentor: name),
                                      rookie: false))
            }
            var roster = clubs[club].players
            for index in roster.indices { step(&roster[index]) }
            clubs[club].players = roster
            for index in practice.indices { step(&practice[index]) }
            if !practice.isEmpty { market?.reserves?.practice[club] = practice }
        }
        inSeasonGains = gains
        if let observer {
            own.sort { abs($0.change) != abs($1.change) ? abs($0.change) > abs($1.change) : $0.playerID < $1.playerID }
            developmentUpdate = DevelopmentUpdate(year: year, week: played, club: observer, players: own)
        }
    }

    /// Take back the season's previews before the offseason computes the year from where the season started.
    static func restoreSeasonStartSkills(_ players: inout [Athlete], gains: [Int: Skills]?) {
        guard let gains else { return }
        for index in players.indices {
            guard let gain = gains[players[index].id] else { continue }
            for skill in PersonnelSkill.allSkills {
                players[index].skills[keyPath: skill.key] = min(99, max(0, players[index].skills[keyPath: skill.key] - gain[keyPath: skill.key]))
            }
        }
    }
}
