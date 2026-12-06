import Foundation

/// Confirmed club employment during one competitive season.
struct FiledRosterSeason: Equatable, Codable {
    let year: Int
    let complete: Bool
    var playersByClub: [Int: Set<Int>]
    // Older files chart active and injured-reserve players only.
    var practiceByClub: [Int: Set<Int>]?
}

/// Players a club let go as free agents during one offseason, keyed by club (#239). Saved; older careers have none.
struct OffseasonDepartures: Equatable, Codable {
    /// The season the offseason leads into.
    let year: Int
    var playersByClub: [Int: Set<Int>]
}

/// Why a club knows a player's true ratings.
enum RosterKnowledge {
    case lastSeason, current, departed
}

// A prepared lookup may have found no season. Keep that result distinct from a lookup still to do.
struct ArchivedRosterSeason {
    let season: PlayerSeason?
}

struct PracticeContractReceipts: Codable, Equatable {
    let year: Int
    let playersByClub: [Int: Set<Int>]
}

extension LeagueMarket {
    mutating func recordPracticeMembership(_ player: Int, club: Int) {
        guard phase == .season else { return }
        if signedPracticeClubs == nil { signedPracticeClubs = [:] }
        signedPracticeClubs?[club, default: []].insert(player)
    }

    mutating func recordActiveDeparture(_ player: Int, from club: Int) {
        guard phase == .season else { return }
        if activeDepartures == nil { activeDepartures = [:] }
        activeDepartures?[club, default: []].insert(player)
    }
}

extension Career {
    // Older versions announced signed practice moves before they recorded membership.
    // Read the closed year's receipts once, independently of current team and training time.
    mutating func recoverPracticeContracts(for completedYear: Int) {
        guard let ledger = market, ledger.priorPracticeReceipts?.year != completedYear,
              let records = ledger.transactions(in: completedYear) else { return }
        let candidates = records.filter {
            $0.phase == .season && (1...22).contains($0.week) && $0.summary.hasSuffix("practice squad.")
                && $0.clubIDs?.count == 1 && $0.playerIDs?.count == 1
        }
        guard !candidates.isEmpty else { return }
        let personnel = currentPersonnel()
        var signed: [Int: Set<Int>] = [:]
        for move in candidates {
            guard let club = move.clubIDs?.first, clubs.indices.contains(club), let player = move.playerIDs?.first,
                  let name = personnel[player]?.player.name ?? filedSeasons(for: player)?.last?.name
                      ?? retirees?.first(where: { $0.id == player })?.athlete.name else { continue }
            let team = clubs[club].name
            if move.summary == "\(name) joined the \(team) practice squad."
                || move.summary == "\(team) released \(name) from its practice squad." {
                signed[club, default: []].insert(player)
            }
        }
        if !signed.isEmpty {
            market?.priorPracticeReceipts = .init(year: completedYear, playersByClub: signed)
        }
    }

    /// A player who leaves before the final has already been filed by his outgoing club.
    /// The remaining active and injured players are still identifiable before spring roster moves.
    mutating func fileCompetitiveRosters() {
        recoverPracticeContracts(for: year)
        guard var ledger = market else { return }
        let previous = ledger.lastRosterSeason.flatMap { $0.year == year ? $0 : nil }
        guard previous?.practiceByClub == nil else { return }
        var members = previous?.playersByClub ?? ledger.activeDepartures ?? [:]
        var practice = ledger.signedPracticeClubs ?? [:]
        for team in clubs {
            if let signed = ledger.reserves?.practice[team.id] {
                practice[team.id, default: []].formUnion(signed.map(\.id))
            }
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
        ledger.lastRosterSeason = .init(year: year, complete: previous?.complete ?? (ledger.recordedFromOpening == true),
                                        playersByClub: members, practiceByClub: practice)
        ledger.signedPracticeClubs = nil
        ledger.activeDepartures = nil
        ledger.recordedFromOpening = nil
        market = ledger
    }

    /// A club knows a player's true ratings from the moment he joins it (active roster, injured reserve or practice
    /// squad), for a player it had last season, and for its own players who left as free agents this offseason until
    /// the next season starts (#239). Nil when the club has only its scouting read.
    func rosterKnowledge(of player: Int, club: Int, archivedSeason: ArchivedRosterSeason? = nil) -> RosterKnowledge? {
        guard clubs.indices.contains(club) else { return nil }
        if wasOnRosterLastSeason(player, club: club, archivedSeason: archivedSeason) { return .lastSeason }
        if clubs[club].players.contains(where: { $0.id == player }) { return .current }
        if let lists = market?.reserves, lists.injured[club]?.contains(where: { $0.id == player }) == true
            || lists.practice[club]?.contains(where: { $0.id == player }) == true { return .current }
        if let ledger = market, ledger.phase.preparesNextSeason, let left = ledger.offseasonDepartures,
           left.year == ledger.newsYear, left.playersByClub[club]?.contains(player) == true { return .departed }
        return nil
    }

    var previousRosterSeasonYear: Int {
        market?.phase == .season || (market == nil && !seasonEnded) ? year - 1 : year
    }

    /// True when this club employed the athlete on its active roster, injured reserve
    /// or signed practice squad in the previous completed season.
    public func wasOnRosterLastSeason(_ player: Int, club: Int) -> Bool {
        wasOnRosterLastSeason(player, club: club, archivedSeason: nil)
    }

    private func wasOnRosterLastSeason(_ player: Int, club: Int, archivedSeason: ArchivedRosterSeason?) -> Bool {
        guard clubs.indices.contains(club) else { return false }
        let target = previousRosterSeasonYear
        if let receipts = market?.priorPracticeReceipts, receipts.year == target,
           receipts.playersByClub[club]?.contains(player) == true { return true }
        // Only contracted active and practice players accrue healthy attendance for that
        // club. This also recovers a signed practice stint from an older active-only archive.
        for attendance in [market?.trainingThisSeason, market?.lastTrainingSeason] {
            if attendance?.year == target, (attendance?.healthyWeeksByClub?[club]?[player] ?? 0) > 0 { return true }
        }
        if target == year, market?.phase == .review,
           market?.reserves?.practice[club]?.contains(where: { $0.id == player }) == true { return true }
        let file = market?.lastRosterSeason.flatMap { $0.year == target ? $0 : nil }
        if file?.playersByClub[club]?.contains(player) == true || file?.practiceByClub?[club]?.contains(player) == true { return true }
        let season: PlayerSeason?
        if let archivedSeason {
            season = archivedSeason.season
        } else {
            season = filedSeasons(for: player)?.last(where: { $0.year == target })
        }
        // Zero-snap practice reviews are filed with the actual year-end club. The review's
        // teaching club can differ when a player moved during the season.
        if let season, season.line.snaps == 0, season.club == club, season.development?.practiceSquad == true { return true }
        if file?.complete == true { return false }
        if target == year {
            if (teamStatistics?[club]?[player]?.snaps ?? 0) > 0 { return true }
            if market?.phase == .review {
                if clubs[club].players.contains(where: { $0.id == player }) { return true }
                if market?.reserves?.injured[club]?.contains(where: { $0.id == player }) == true { return true }
            }
        }
        // Use the club credited with the actual work on older game files.
        guard let season else { return false }
        if let splits = season.splits { return (splits[club]?.snaps ?? 0) > 0 }
        return season.club == club && season.line.snaps > 0
    }
}
