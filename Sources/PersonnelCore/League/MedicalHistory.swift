import Foundation

public struct InjuryRecord: Codable, Equatable {
    public let year, week, club, expectedWeeks: Int
    public let preseason: Bool
}

extension Career {
    mutating func recordInjury(_ event: PlayEvent, home: Int, away: Int, preseason: Bool) {
        guard let player = event.injuredID, let weeks = event.recoveryWeeks, weeks > 0 else { return }
        let club = clubs[home].players.contains { $0.id == player } ? home : away
        let report = InjuryRecord(year: preseason ? year + 1 : year, week: preseason ? (campGamesPlayed ?? 1) : week,
                                  club: club, expectedWeeks: weeks, preseason: preseason)
        if injuriesByPlayer == nil { injuriesByPlayer = [:] }
        injuriesByPlayer?[player, default: []].append(report)
    }
}
