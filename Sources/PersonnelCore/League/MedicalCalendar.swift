enum MedicalCalendar {
    static let toRetention = 5
    static let toDraft = 6
    static let toCamp = 16
    static let exhibitions = 3
    static let offseason = toRetention + toDraft + toCamp + exhibitions

    /// Time from today's decision to the first week covered by a contract.
    static func beforeContract(phase: LeaguePhase, week: Int, played: Int?, offset: Int,
                               championshipWeek: Int = LeagueRules.standardSeasonWeeks + 4) -> Int {
        let fullYear = championshipWeek + offseason
        switch phase {
        case .season:
            guard offset > 0 else { return 0 }
            return max(0, championshipWeek + 1 - week) + offseason + (offset - 1) * fullYear
        case .review:
            return offseason + max(0, offset - 1) * fullYear
        case .retention, .freeAgency:
            return toDraft + toCamp + exhibitions + offset * fullYear
        case .draft:
            return toCamp + exhibitions + offset * fullYear
        case .camp:
            return max(0, exhibitions - (played ?? 0)) + offset * fullYear
        }
    }
}
