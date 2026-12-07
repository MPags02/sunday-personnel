struct ClubPracticeWeeks: Codable, Equatable {
    let healthy, attached: Int
}

/// Team meetings and the under-contract weeks used to attribute teaching are
/// distinct from being available for a recorded on-field practice.
struct SeasonFieldPractice {
    let missedShare: Double
    let atReportingClub: ClubPracticeWeeks?

    init?(player: Int, instruction: PlayerInstruction?, reportingClub: Int, files: [Int: [Int: Int]],
          regularSeasonWeeks: Int = LeagueRules.standardSeasonWeeks) {
        guard !files.isEmpty, let instruction, instruction.earlierWeeks == 0 else { return nil }
        var weeksByClub: [Int: Int] = [:]
        for term in instruction.terms { weeksByClub[term.staff.club, default: 0] += term.weeks }
        let attached = weeksByClub.values.reduce(0, +)
        guard (1...regularSeasonWeeks).contains(attached) else { return nil }
        var missed = 0
        var local: ClubPracticeWeeks?
        for (club, weeks) in weeksByClub {
            guard let file = files[club] else { continue }
            let healthy = file[player] ?? 0
            guard (0...weeks).contains(healthy) else { continue }
            missed += weeks - healthy
            if club == reportingClub && healthy < weeks { local = ClubPracticeWeeks(healthy: healthy, attached: weeks) }
        }
        guard missed > 0 else { return nil }
        missedShare = Double(missed) / Double(attached)
        atReportingClub = local
    }
}

extension TrainingAttendance {
    func completePracticeFiles(for season: Int, regularSeasonWeeks: Int = LeagueRules.standardSeasonWeeks) -> [Int: [Int: Int]] {
        guard year == season, observedWeeks == regularSeasonWeeks, let healthyWeeksByClub else { return [:] }
        // Old saves can acquire this field halfway through the year. One full-season
        // participant proves this club captured every weekly session.
        return healthyWeeksByClub.filter { $0.value.values.contains(observedWeeks) }
    }
}
