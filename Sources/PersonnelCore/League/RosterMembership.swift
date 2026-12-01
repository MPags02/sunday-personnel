import Foundation

/// The active and injured-reserve roster during one competitive season.
struct FiledRosterSeason: Equatable, Codable {
    let year: Int
    let complete: Bool
    var playersByClub: [Int: Set<Int>]
}

extension LeagueMarket {
    mutating func recordActiveDeparture(_ player: Int, from club: Int) {
        guard phase == .season else { return }
        if activeDepartures == nil { activeDepartures = [:] }
        activeDepartures?[club, default: []].insert(player)
    }
}

extension Career {
    /// A player who leaves before the final has already been filed by his outgoing club.
    /// The remaining active and injured players are still identifiable before spring roster moves.
    mutating func fileCompetitiveRosters() {
        guard var ledger = market, ledger.lastRosterSeason?.year != year else { return }
        var members = ledger.activeDepartures ?? [:]
        for team in clubs {
            members[team.id, default: []].formUnion(team.players.map(\.id))
            if let injured = ledger.reserves?.injured[team.id] {
                members[team.id, default: []].formUnion(injured.map(\.id))
            }
        }
        // An upgrade during this season may have missed a departure. Club-specific
        // work already charted before the upgrade remains positive evidence.
        if ledger.recordedFromOpening != true {
            for (club, lines) in teamStatistics ?? [:] {
                members[club, default: []].formUnion(lines.compactMap { $0.value.snaps > 0 ? $0.key : nil })
            }
        }
        ledger.lastRosterSeason = .init(year: year, complete: ledger.recordedFromOpening == true, playersByClub: members)
        ledger.activeDepartures = nil
        ledger.recordedFromOpening = nil
        market = ledger
    }

    /// True when this club employed the athlete on its active roster or injured reserve
    /// during the previous completed season. A new offer, camp invite or practice-only contract
    /// carries no evidence of that season's active membership.
    public func wasOnRosterLastSeason(_ player: Int, club: Int) -> Bool {
        guard clubs.indices.contains(club) else { return false }
        let target = market?.phase == .season || (market == nil && !seasonEnded) ? year - 1 : year
        if let file = market?.lastRosterSeason, file.year == target {
            if file.playersByClub[club]?.contains(player) == true { return true }
            if file.complete { return false }
        }
        if target == year {
            if (teamStatistics?[club]?[player]?.snaps ?? 0) > 0 { return true }
            if market?.phase == .review {
                if clubs[club].players.contains(where: { $0.id == player }) { return true }
                if market?.reserves?.injured[club]?.contains(where: { $0.id == player }) == true { return true }
            }
        }
        // An older season's attributed on-field work supports familiarity. A zero-snap
        // year-end development row can also belong to a practice player.
        guard let season = playerHistory?[player]?.last(where: { $0.year == target }) else { return false }
        if let splits = season.splits { return (splits[club]?.snaps ?? 0) > 0 }
        return season.club == club && season.line.snaps > 0
    }
}
