import Foundation

/// A player on another club's practice squad whom a club may sign to its active roster (#508).
public struct PracticeTarget: Identifiable, Equatable {
    public let player: Athlete
    public let owner: Int
    public var id: Int { player.id }
}

public extension Career {
    /// The practice players a club has shielded from other clubs. The GM chooses his own, up to the limit.
    /// A rival shields its best by its own exact knowledge of them (#237).
    func practiceProtection(for club: Int) -> Set<Int> {
        let squad = market?.reserves?.practice[club] ?? []
        if club == userClub {
            let chosen = Set(market?.reserves?.practiceProtected?[club] ?? [])
            return Set(squad.map(\.id)).intersection(chosen)
        }
        return Set(squad.sorted { ($0.grade, -$0.id) > ($1.grade, -$1.id) }.prefix(Self.practiceProtectionLimit).map(\.id))
    }

    /// Shield one of the GM's practice players from other clubs, or lift the shield.
    mutating func setPracticeProtection(_ id: Int, protected: Bool) throws {
        guard let club = userClub, var lists = market?.reserves,
              lists.practice[club]?.contains(where: { $0.id == id }) == true else { throw DealError.notEligible }
        var chosen = Array(practiceProtection(for: club)).sorted()
        chosen.removeAll { $0 == id }
        if protected {
            guard chosen.count < Self.practiceProtectionLimit else { throw DealError.notEligible }
            chosen.append(id)
        }
        if lists.practiceProtected == nil { lists.practiceProtected = [:] }
        lists.practiceProtected?[club] = chosen
        market?.reserves = lists
    }

    /// Every unprotected player on another club's practice squad, in season.
    func practiceTargets(for club: Int) -> [PracticeTarget] {
        guard let ledger = market, ledger.phase == .season, let lists = ledger.reserves else { return [] }
        return lists.practice.keys.sorted().filter { $0 != club }.flatMap { owner -> [PracticeTarget] in
            let shielded = practiceProtection(for: owner)
            return (lists.practice[owner] ?? []).filter { !shielded.contains($0.id) }.map { PracticeTarget(player: $0, owner: owner) }
        }
    }

    /// What signing a practice player to the active roster adds to this year's cap.
    func practiceSigningToActiveCharge(_ id: Int) -> Int {
        Deal(developmental: .active, week: practicePayWeek, years: market?.contracts[id]?.firstActiveRookieTerm ?? 1).current
    }

    /// The GM signs a player off another club's practice squad to his active roster.
    mutating func signFromPracticeSquad(_ id: Int) throws {
        guard let club = userClub else { throw DealError.notEligible }
        try signFromPracticeSquad(id, for: club)
    }

    /// The best healthy, unprotected practice player elsewhere at a position, when the club's staff reads him
    /// above every free agent it could sign there. Other clubs' players are judged by the staff's read (#237).
    internal func practiceTarget(at position: Position, for club: Int) -> Athlete? {
        guard let ledger = market, clubs[club].players.count < 53 else { return nil }
        func read(_ player: Athlete) -> Int { staffGrade(of: player, for: club) }
        let room = ledger.capRoom(for: clubs[club])
        let targets = practiceTargets(for: club).map(\.player).filter {
            $0.position == position && $0.weeksOut == 0 && practiceSigningToActiveCharge($0.id) <= room
        }
        guard let best = targets.max(by: { (read($0), -$0.id) < (read($1), -$1.id) }) else { return nil }
        let bestFree = ledger.freeAgents.filter { $0.position == position && $0.weeksOut == 0 }.map(read).max() ?? 0
        return read(best) > bestFree ? best : nil
    }

    internal mutating func signFromPracticeSquad(_ id: Int, for club: Int) throws {
        guard var m = market, m.phase == .season, var lists = m.reserves, clubs.indices.contains(club) else { throw DealError.wrongPhase }
        guard let owner = lists.practice.keys.sorted().first(where: { key in
            key != club && lists.practice[key]?.contains(where: { $0.id == id }) == true
        }), let index = lists.practice[owner]?.firstIndex(where: { $0.id == id }),
              !practiceProtection(for: owner).contains(id) else { throw DealError.notEligible }
        guard clubs[club].players.count < 53 else { throw DealError.fullRoster }
        let deal = Deal(developmental: .active, week: practicePayWeek, years: m.contracts[id]?.firstActiveRookieTerm ?? 1)
        guard deal.salaries.enumerated().allSatisfy({ year, salary in salary <= m.capRoom(for: clubs[club], year: year) }) else {
            throw DealError.overCap
        }
        guard let player = lists.practice[owner]?.remove(at: index) else { throw DealError.notEligible }
        lists.practiceProtected?[owner]?.removeAll { $0 == id }
        m.contracts[id] = deal
        m.reserves = lists
        m.appendNews("\(clubs[club].name) signed \(player.name) off the \(clubs[owner].name) practice squad.",
                     clubs: [club, owner], players: [id])
        market = m
        // A rival places him by its read. The GM's chart is his own, so the newcomer goes to the bottom of it.
        if club == userClub {
            clubs[club].activate(player, restoring: nil)
        } else {
            let read = staffGrade(of: player, for: club)
            let rank = clubs[club].depth(at: player.position).filter { staffGrade(of: $0, for: club) > read }.count
            clubs[club].activate(player, restoring: rank)
        }
    }

    /// Practice players other clubs signed away from a club since the last week was played, for the Office.
    func practiceDepartures(from club: Int) -> [String] {
        guard let ledger = market, ledger.phase == .season, week > 1 else { return [] }
        let marker = "off the \(clubs[club].name) practice squad"
        return (ledger.transactions(in: ledger.newsYear ?? year) ?? []).filter { $0.week == week - 1 && $0.summary.contains(marker) }.map(\.summary)
    }
}
