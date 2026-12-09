import Foundation

struct BonusProration: Codable, Equatable {
    let club: Int
    var charges: [Int]

    var remaining: Int { charges.reduce(0, +) }

    func charge(in year: Int) -> Int {
        charges.indices.contains(year) ? charges[year] : 0
    }

    mutating func add(_ amount: Int, years: Int) {
        while charges.count < years { charges.append(0) }
        for year in 0..<years {
            charges[year] += amount / years + (year < amount % years ? 1 : 0)
        }
    }
}

public struct RestructureSeason: Identifiable, Equatable {
    public let year, capCharge, room, deadIfReleased: Int
    public var id: Int { year }
}

public struct RestructureQuote: Equatable {
    public let bonus, roomCreated, newGuarantee: Int
    public let seasons: [RestructureSeason]
    public let accepted: Bool
    public var fitsCap: Bool { seasons.allSatisfy { $0.room >= 0 } }
}

struct RivalSalaryConversion {
    let player: Athlete
    let quote: RestructureQuote
}

extension LeagueMarket {
    public func scheduledBonus(for player: Int, year: Int = 0) -> Int {
        bonusProration?[player]?.charge(in: year) ?? 0
    }

    public func remainingBonus(for player: Int) -> Int {
        bonusProration?[player]?.remaining ?? 0
    }

    func scheduledBonuses(for club: Int, year: Int) -> Int {
        guard let bonusProration else { return 0 }
        return bonusProration.values.reduce(0) { $0 + ($1.club == club ? $1.charge(in: year) : 0) }
    }

    func bonusAcceleration(for player: Int) -> Int {
        remainingBonus(for: player) - scheduledBonus(for: player)
    }

    func bonusDifferenceOnDeparture(for player: Int, year: Int) -> Int {
        year == 0 ? bonusAcceleration(for: player) : -scheduledBonus(for: player, year: year)
    }

    func releaseSavings(for player: Int) -> Int {
        guard let deal = contracts[player] else { return 0 }
        return deal.current - (releaseCharges(for: player).first ?? 0) - bonusAcceleration(for: player)
    }

    mutating func accelerateBonus(for player: Int, from club: Int) {
        guard let bonus = bonusProration?[player], bonus.club == club else { return }
        bonusProration?[player] = nil
        if bonusProration?.isEmpty == true { bonusProration = nil }
        if dead[club]?.isEmpty != false { dead[club] = [0] }
        dead[club]?[0] += bonus.remaining
    }

    mutating func advanceBonusYear() {
        guard var bonuses = bonusProration else { return }
        for (player, bonus) in bonuses {
            let later = Array(bonus.charges.dropFirst())
            bonuses[player] = later.contains(where: { $0 > 0 }) ? BonusProration(club: bonus.club, charges: later) : nil
        }
        bonusProration = bonuses.isEmpty ? nil : bonuses
    }

    func restructureLimit(for deal: Deal, week: Int) -> Int {
        guard phase != .review, week <= Self.finalRegularWeek, deal.developmentalPay == nil, deal.years >= 2 else { return 0 }
        let minimum = Self.minimumSalary - Self.minimumSalary * (max(1, week) - 1) / Self.finalRegularWeek
        // At least one thousand must move to a later year to create room.
        let signingBonus = deal.proration?.first ?? 0
        let available = deal.current - signingBonus - minimum
        return available >= 2 ? available : 0
    }

    mutating func convertSalary(_ amount: Int, for player: Int, club: Int, week: Int) throws {
        guard let deal = contracts[player] else { throw DealError.invalidTerms }
        let conversion = try salaryConversion(amount, deal: deal, bonus: bonusProration?[player], club: club, week: week)
        contracts[player] = conversion.deal
        if bonusProration == nil { bonusProration = [:] }
        bonusProration?[player] = conversion.bonus
    }

    fileprivate func salaryConversion(_ amount: Int, deal: Deal, bonus: BonusProration?, club: Int, week: Int)
        throws -> (deal: Deal, bonus: BonusProration) {
        guard amount >= 2, amount <= restructureLimit(for: deal, week: week),
              bonus == nil || bonus?.club == club else { throw DealError.invalidTerms }
        var deal = deal
        var bonus = bonus ?? BonusProration(club: club, charges: [])
        bonus.add(amount, years: deal.years)
        deal.convertCurrentSalary(amount, week: week)
        return (deal, bonus)
    }

    fileprivate func restructureSalaryReduction(for player: Int, club: GameClub, amount: Int) -> Int {
        let reserves = (reserves?.practice[club.id] ?? []) + (reserves?.injured[club.id] ?? [])
        let reserveReduction = reserves.reduce(0) { $0 + ($1.id == player ? amount : 0) }
        if phase != .camp {
            return club.players.reduce(reserveReduction) { $0 + ($1.id == player ? amount : 0) }
        }

        // A salary can fall below the camp cutoff. Removing its roster entry shows the most
        // salary the conversion can save after another contract starts to count.
        var remaining = club
        var committed = self.committed(remaining)
        var reduction = reserveReduction
        for index in club.players.indices.reversed() where club.players[index].id == player {
            remaining.players.remove(at: index)
            let next = self.committed(remaining)
            reduction += min(amount, committed - next)
            committed = next
        }
        return reduction
    }
}

public extension Career {
    func contractRestructureLimit(_ player: Int) -> Int {
        guard let id = userClub, let ledger = market, clubs[id].players.contains(where: { $0.id == player }),
              let contract = ledger.contracts[player] else { return 0 }
        return ledger.restructureLimit(for: contract, week: regularSigningWeek)
    }

    func restructureQuote(for player: Int, amount: Int) throws -> RestructureQuote {
        guard let id = userClub, let ledger = market, let athlete = clubs[id].players.first(where: { $0.id == player }) else {
            throw DealError.notEligible
        }
        return try restructureQuote(athlete, club: clubs[id], amount: amount, ledger: ledger)
    }

    mutating func restructure(_ player: Int, amount: Int) throws {
        let quote = try restructureQuote(for: player, amount: amount)
        guard quote.accepted else { throw DealError.restructureDeclined }
        guard quote.fitsCap else { throw DealError.overCap }
        guard let id = userClub, let athlete = clubs[id].players.first(where: { $0.id == player }), var ledger = market else {
            throw DealError.notEligible
        }
        try postRestructure(athlete, club: id, quote: quote, ledger: &ledger)
        market = ledger
    }

    internal func restructureQuote(_ player: Athlete, club: GameClub, amount: Int, ledger: LeagueMarket) throws -> RestructureQuote {
        guard let before = ledger.contracts[player.id] else { throw DealError.notEligible }
        let priorBonus = ledger.bonusProration?[player.id]
        let (after, bonus) = try ledger.salaryConversion(amount, deal: before, bonus: priorBonus, club: club.id, week: regularSigningWeek)
        let newGuarantee = amount + after.guaranteed - before.guaranteed
        let preference = PlayerPreferences(player)
        let accepted = newGuarantee > 0 || preference.security >= preference.ambition
        let existingEarned = ledger.activePayroll?.earnedByClub[club.id]?[player.id] ?? 0
        let salaryReduction = ledger.restructureSalaryReduction(for: player.id, club: club, amount: before.current - after.current)
        let roomCreated = salaryReduction + (priorBonus?.charge(in: 0) ?? 0) - bonus.charge(in: 0)
        var term = after
        var extensionDeal = ledger.extensions[player.id]
        let years = term.years + (extensionDeal?.years ?? 0)
        let seasons = (0..<years).map { offset in
            let bonusCharge = bonus.charge(in: offset)
            let restructureBonus = bonus.charges.dropFirst(offset).reduce(0, +)
            let dead = term.releaseCharges.reduce(0, +) + (extensionDeal?.releaseCharges.reduce(0, +) ?? 0) + restructureBonus
            let roomDelta = offset == 0 ? roomCreated : (priorBonus?.charge(in: offset) ?? 0) - bonusCharge
            let season = RestructureSeason(year: personnelYear + offset,
                capCharge: term.current + bonusCharge + (offset == 0 ? existingEarned : 0),
                room: ledger.capRoom(for: club, year: offset) + roomDelta, deadIfReleased: dead)
            term.payYear()
            if term.years == 0, let next = extensionDeal {
                term = next
                extensionDeal = nil
            }
            return season
        }
        return RestructureQuote(bonus: amount, roomCreated: roomCreated, newGuarantee: newGuarantee,
                                seasons: seasons, accepted: accepted)
    }

    internal func postRestructure(_ player: Athlete, club: Int, quote: RestructureQuote, ledger: inout LeagueMarket) throws {
        try ledger.convertSalary(quote.bonus, for: player.id, club: club, week: regularSigningWeek)
        ledger.appendNews("\(clubs[club].name) restructured \(player.name)'s contract. \(contractDollars(quote.bonus)) converted to a bonus and \(contractDollars(quote.roomCreated)) in cap room created.",
                          clubs: [club], players: [player.id])
    }
}

extension Career {
    // A club uses a starter it still plans to keep. The extra cap charges must leave the draft and room minimum funded.
    func rivalSalaryConversion(for club: GameClub, signing position: Position, shortfall: Int,
                               ledger: LeagueMarket) -> RivalSalaryConversion? {
        let inSeason = ledger.phase == .season && week <= 18
        guard shortfall > 0, ledger.phase == .freeAgency || inSeason, club.id != userClub else { return nil }
        let starters = Position.allCases.flatMap { club.depth(at: $0).prefix($0.startingJobs(in: club.plan)) }
        let plans = starters.compactMap { player -> RivalSalaryConversion? in
            guard player.weeksOut == 0, player.age <= 30, ledger.remainingBonus(for: player.id) == 0,
                  let deal = ledger.contracts[player.id], deal.years > 1,
                  (inSeason ? deal.originalAnnual : deal.current) >= player.position.starterSalary else { return nil }
            let years = deal.years
            let amount = (shortfall * years + years - 2) / (years - 1)
            guard let quote = try? restructureQuote(player, club: club, amount: amount, ledger: ledger),
                  quote.accepted, quote.fitsCap, quote.roomCreated >= shortfall else { return nil }
            for offset in 1..<years {
                let charge = amount / years + (offset < amount % years ? 1 : 0)
                guard signingRoom(ledger, club: club, signing: position, offset: offset) >= charge else { return nil }
            }
            return RivalSalaryConversion(player: player, quote: quote)
        }
        return plans.min { first, second in
            // Move the least cash needed to cover the offer. Retain the more secure starter if the terms tie.
            if first.quote.bonus != second.quote.bonus { return first.quote.bonus < second.quote.bonus }
            let lhs = staffGrade(of: first.player, for: club.id), rhs = staffGrade(of: second.player, for: club.id)
            return lhs != rhs ? lhs > rhs : first.player.id < second.player.id
        }
    }
}
