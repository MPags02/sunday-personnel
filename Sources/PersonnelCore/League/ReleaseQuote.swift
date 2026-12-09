import Foundation

/// What releasing one of the GM's players does to the cap, shown before he confirms (#453).
/// Every number is the difference between the ledger now and the ledger after the same release the button
/// performs, so the quote follows the release rules wherever they change.
public struct ReleaseQuote: Equatable {
    /// One league year of the quote: the cap charge that stays and the cap room the release opens.
    public struct Year: Equatable, Identifiable {
        public let year: Int
        /// His cap number while he stays.
        public let capNumber: Int
        /// The guaranteed money still charged after he goes.
        public let deadCap: Int
        public var savings: Int { capNumber - deadCap }
        public var id: Int { year }
    }

    /// Salary still payable this season.
    public let salary: Int
    /// Guaranteed money still owed, with an agreed extension's guarantee.
    public let guaranteed: Int
    /// This league year first, then each later year with a cap number or a charge.
    public let years: [Year]
    public let capRoomNow, capRoomAfter: Int
    /// A young player under contract passes through waivers. A claiming club takes the contract and its charges.
    public let waivers: Bool

    public var deadCapTotal: Int { years.reduce(0) { $0 + $1.deadCap } }
}

public extension Career {
    /// Why the GM cannot release this player now, in the words the release itself would give, or nil when he can.
    func releaseBlock(for player: Int) -> String? {
        guard let club = userClub else { return DealError.notEligible.rawValue }
        do {
            guard let ledger = market else { throw DealError.notEligible }
            _ = try ledger.activeReleaseIndex(player, from: clubs[club])
            return nil
        } catch DealError.wrongPhase {
            switch market?.phase {
            case .review?: return "Releases reopen when the retention period opens."
            case .draft?: return "Releases reopen after the draft."
            default: return "Releases reopen when the league year allows roster moves."
            }
        }
        catch {
            if market?.phase == .season, clubs[club].players.count <= 22 { return "The active roster cannot drop below 22 players." }
            return (error as? LocalizedError)?.errorDescription ?? DealError.notEligible.rawValue
        }
    }

    /// This year's cap savings for each player the GM can release from the active payroll.
    func payrollReleaseSavings() -> [Int: Int] {
        guard let clubID = userClub, let ledger = market else { return [:] }
        let club = clubs[clubID]
        let committed = ledger.committed(club)
        let room = ledger.adjustedCap(for: clubID) - committed
        let retained = (ledger.reserves?.practice[clubID] ?? []) + (ledger.reserves?.injured[clubID] ?? [])
        let assignments = (club.players + retained).reduce(into: [Int: Int]()) {
            $0[$1.id, default: 0] += 1
        }
        var savings: [Int: Int] = [:]
        for (index, player) in club.players.enumerated() {
            let id = player.id
            guard (try? ledger.checkActiveRelease(id, from: club, availableRoom: room)) != nil else { continue }
            if assignments[id, default: 0] > 1 {
                // Releasing the contract also removes the charge from any duplicate roster assignment.
                savings[id] = releaseQuote(for: id)?.years.first?.savings
                continue
            }
            // The live cap calculator accounts for the salary that moves above the cutoff in camp.
            var remaining = club
            remaining.players.remove(at: index)
            let outgoingSalary = committed - ledger.committed(remaining)
            let guaranteedCharge = ledger.releaseCharges(for: id).first ?? 0
            let bonus = ledger.bonusProration?[id]?.club == clubID ? ledger.bonusAcceleration(for: id) : 0
            savings[id] = outgoingSalary - guaranteedCharge - bonus
        }
        return savings
    }

    /// The cap consequences of releasing one of the GM's own players today.
    func releaseQuote(for player: Int) -> ReleaseQuote? {
        guard let club = userClub, let ledger = market, let deal = ledger.contracts[player],
              let index = try? ledger.activeReleaseIndex(player, from: clubs[club]) else { return nil }
        var remaining = clubs[club]
        let athlete = remaining.players.remove(at: index)
        remaining.vacateReturns(player)
        var after = ledger
        let (_, agreed) = after.closeReleasedContract(for: player, from: club)
        let span = max(deal.years + (agreed?.years ?? 0), after.dead[club]?.count ?? 0, 1)
        let start = personnelYear
        let years: [ReleaseQuote.Year] = (0..<span).compactMap { offset in
            let before = ledger.dead[club] ?? [], later = after.dead[club] ?? []
            let charge = (later.indices.contains(offset) ? later[offset] : 0) - (before.indices.contains(offset) ? before[offset] : 0)
            let saved = ledger.committed(clubs[club], year: offset) - after.committed(remaining, year: offset)
            guard offset == 0 || charge != 0 || saved != 0 else { return nil }
            return ReleaseQuote.Year(year: start + offset, capNumber: saved + charge, deadCap: charge)
        }
        let waivers = LeagueMarket.releaseRequiresWaivers(athlete, contract: deal)
            || (ledger.reserves?.waivers.contains { $0.athlete.id == player } ?? false)
        return ReleaseQuote(salary: deal.current, guaranteed: deal.guaranteed + (agreed?.guaranteed ?? 0), years: years,
                            capRoomNow: ledger.capRoom(for: clubs[club]), capRoomAfter: after.capRoom(for: remaining),
                            waivers: waivers)
    }
}

/// One league year of a player's contract as the payroll books it: the salary and how much of it is guaranteed.
public struct ContractYearLine: Equatable, Identifiable {
    public let year, salary, guaranteed: Int
    /// The year belongs to an extension that starts when the current deal ends.
    public let fromExtension: Bool
    public var id: Int { year }
}

public extension Career {
    /// A signed player's remaining contract year by year, an agreed extension included.
    func contractYearLines(for player: Int) -> [ContractYearLine] {
        guard let ledger = market, let deal = ledger.contracts[player] else { return [] }
        var lines = zip(deal.salaries, deal.releaseCharges).enumerated().map { offset, year in
            ContractYearLine(year: personnelYear + offset, salary: year.0, guaranteed: year.1, fromExtension: false)
        }
        if let agreed = ledger.extensions[player] {
            lines += zip(agreed.salaries, agreed.releaseCharges).enumerated().map { offset, year in
                ContractYearLine(year: personnelYear + deal.years + offset, salary: year.0, guaranteed: year.1, fromExtension: true)
            }
        }
        return lines
    }
}
