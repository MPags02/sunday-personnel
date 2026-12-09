import Foundation

/// All amounts are in thousands. A club retains the salary its players earned while on its payroll.
struct ActivePayroll: Codable, Equatable {
    var throughWeek = 0
    var earnedByClub: [Int: [Int: Int]] = [:]
    // An old save booked an entire contract against its current holder. Keep that balance
    // without claiming to know which employer issued paychecks before the file was upgraded.
    var legacyOpeningBalance: [Int: Int] = [:]

    func total(for club: Int) -> Int {
        (legacyOpeningBalance[club] ?? 0) + (earnedByClub[club]?.values.reduce(0, +) ?? 0)
    }
}

struct ActiveSalarySchedule: Codable, Equatable {
    let seasonRate, bookedSalary, bookedGuarantee, firstWeek: Int
    var revision: SalaryRevision?

    var seasonSalary: Int { revision.map { $0.earned + $0.remaining } ?? bookedSalary }
    var payableSalary: Int { revision?.remaining ?? bookedSalary }

    func earned(through week: Int) -> Int {
        let from = revision?.fromWeek ?? firstWeek
        let length = max(1, 19 - from)
        let weeks = min(length, max(0, week - from + 1))
        return payableSalary * weeks / length
    }
}

struct SalaryRevision: Codable, Equatable {
    let fromWeek, earned, remaining: Int
}

extension Deal {
    mutating func convertCurrentSalary(_ amount: Int, week: Int) {
        if var schedule = activeSalary {
            schedule.revision = SalaryRevision(fromWeek: max(week, schedule.firstWeek),
                                                earned: schedule.seasonSalary - current, remaining: current - amount)
            activeSalary = schedule
        }
        salaries[0] -= amount
        guaranteed = max(remainingProration, guaranteed - amount)
    }

    var partialSeasonPay: String? {
        guard let schedule = activeSalary, schedule.firstWeek > 1 else { return nil }
        let cash = contractDollars(schedule.bookedSalary)
        if schedule.firstWeek > 18 {
            let later = salaries.dropFirst().reduce(0, +)
            return later > 0 ? "\(cash) postseason signing pay · \(contractDollars(later)) in future salaries" : "\(cash) postseason signing pay"
        }
        let weeks = 19 - schedule.firstWeek
        return "\(cash) for \(weeks) salary \(weeks == 1 ? "week" : "weeks") · \(contractDollars(originalAnnual))/yr"
    }

    /// Produce the payable schedule for a new contract. A GM specifies an actual guarantee.
    /// CPU agents negotiate at annual rates and convert their first-year guarantee to cash.
    func starting(in week: Int, guaranteeIsCash: Bool) throws -> Deal {
        guard (2...22).contains(week), activeSalary == nil, developmentalPay == nil,
              let rate = salaries.first else { return self }
        if week > 18 {
            // No regular-season base remains. A guarantee can cover future salaries;
            // any promised amount beyond them is payable immediately by this club.
            let cash = max(0, guaranteed - salaries.dropFirst().reduce(0, +))
            var result = self
            result.salaries[0] = cash
            result.postseasonBaseAnnual = salaries.dropFirst().reduce(0, +) / max(1, years - 1)
            result.activeSalary = ActiveSalarySchedule(seasonRate: rate, bookedSalary: cash,
                                                       bookedGuarantee: guaranteed, firstWeek: week)
            result.fitProration()
            return result
        }
        let remaining = rate - rate * (week - 1) / 18
        var result = self
        result.salaries[0] = remaining
        if guaranteeIsCash {
            guard guaranteed <= result.salaries.reduce(0, +) else { throw DealError.remainingGuarantee }
        } else {
            let now = min(rate, guaranteed)
            result.guaranteed = now - now * (week - 1) / 18 + max(0, guaranteed - now)
        }
        result.fitProration()
        result.activeSalary = ActiveSalarySchedule(seasonRate: rate, bookedSalary: remaining,
                                                  bookedGuarantee: result.guaranteed, firstWeek: week)
        return result
    }

    /// Compare like annual rates when a six-week and a full-season opportunity are on the table.
    var annualOffer: Deal {
        guard let schedule = activeSalary, (2...18).contains(schedule.firstWeek), schedule.bookedSalary > 0 else { return self }
        var proposal = self
        let currentGuarantee = min(schedule.bookedGuarantee, schedule.bookedSalary)
        proposal.salaries[0] = schedule.seasonRate
        proposal.guaranteed = Int((Double(currentGuarantee) * Double(schedule.seasonRate) / Double(schedule.bookedSalary)).rounded())
            + max(0, schedule.bookedGuarantee - currentGuarantee)
        proposal.activeSalary = nil
        return proposal
    }

    var atSigning: Deal {
        guard let schedule = activeSalary else { return self }
        var proposal = self
        proposal.salaries[0] = schedule.bookedSalary
        proposal.guaranteed = schedule.bookedGuarantee
        return proposal
    }

    /// Move a past installment out of the remaining contract without changing next year's salary.
    mutating func earnSalary(through week: Int, firstWeek: Int = 1) -> Int {
        guard developmentalPay == nil, !salaries.isEmpty, current > 0 else { return 0 }
        let schedule = activeSalary ?? ActiveSalarySchedule(seasonRate: current, bookedSalary: current,
                                                            bookedGuarantee: guaranteed, firstWeek: firstWeek)
        activeSalary = schedule
        let earned = max(0, schedule.earned(through: week) - (schedule.payableSalary - current))
        // The season's signing-bonus share is charged as the season is played.
        if var shares = proration, let share = shares.first, share > 0, current > 0 {
            shares[0] = share - share * earned / current
            proration = shares
        }
        salaries[0] -= earned
        guaranteed = max(0, guaranteed - earned)
        fitProration()
        return earned
    }

    func matchesSigning(_ signed: Deal) -> Bool {
        if self == signed { return true }
        var restored = atSigning
        if signed.activeSalary == nil { restored.activeSalary = nil }
        // Weekly pay also charges the season's bonus share, so the share left is not part of the signed terms.
        restored.proration = signed.proration
        return restored == signed
    }
}

extension LeagueMarket {
    func releaseImpact(_ player: Int) -> String? {
        guard let terms = contracts[player] else { return nil }
        let saved = releaseSavings(for: player)
        let next = extensions[player]
        let signingBonus = terms.remainingProration + (next?.remainingProration ?? 0)
        let guaranteedSalary = terms.guaranteed + (next?.guaranteed ?? 0) - signingBonus
        let cap = saved < 0 ? "Cap room used now · \(contractDollars(-saved))" : "Cap room freed now · \(contractDollars(saved))"
        let bonus = signingBonus + remainingBonus(for: player)
        let acceleration = bonus > 0 ? "\nBonus charged on release · \(contractDollars(bonus))" : ""
        return "\(cap)\nRemaining guaranteed salary · \(contractDollars(guaranteedSalary))\(acceleration)"
    }

    mutating func payPostseasonSigning(_ player: Int, club: Int, week: Int) {
        guard (19...22).contains(week), contracts[player]?.activeSalary?.firstWeek == week,
              let cash = contracts[player]?.earnSalary(through: week), cash > 0 else { return }
        if activePayroll == nil { activePayroll = ActivePayroll(throughWeek: 18) }
        activePayroll?.earnedByClub[club, default: [:]][player, default: 0] += cash
    }

    mutating func recordActiveWeek(_ week: Int, clubs: [GameClub]) {
        guard (1...18).contains(week), (activePayroll?.throughWeek ?? 0) < week else { return }
        var payroll = activePayroll ?? ActivePayroll()
        for club in clubs {
            let paid = club.players + (reserves?.injured[club.id] ?? []) + (reserves?.practice[club.id] ?? [])
            for player in paid {
                guard let earned = contracts[player.id]?.earnSalary(through: week), earned > 0 else { continue }
                payroll.earnedByClub[club.id, default: [:]][player.id, default: 0] += earned
            }
        }
        // A claim can settle after a salary week passes. The next employer assumes
        // the weeks still left. The old club keeps any guaranteed week spent on waivers.
        if var lists = reserves {
            for index in lists.waivers.indices {
                _ = lists.waivers[index].contract.earnSalary(through: week)
            }
            reserves = lists
        }
        payroll.throughWeek = week
        activePayroll = payroll
    }
}

extension Career {
    var regularSigningWeek: Int { market?.phase == .season ? week : 1 }

    func annualOfferRoom(_ cash: Int) -> Int {
        let week = regularSigningWeek
        guard (2...18).contains(week), cash > 0 else { return cash }
        return cash * 18 / (19 - week)
    }

    func annualOfferRoom(_ cash: [Int]) -> [Int] {
        guard let first = cash.first else { return [] }
        return [annualOfferRoom(first)] + cash.dropFirst()
    }

    mutating func restoreActivePayroll() {
        guard var ledger = market, ledger.activePayroll == nil, [.season, .review].contains(ledger.phase) else { return }
        let completed = min(18, max(0, week - 1))
        var payroll = ActivePayroll(throughWeek: completed)
        if completed > 0 {
            for club in clubs {
                let held = club.players + (ledger.reserves?.injured[club.id] ?? []) + (ledger.reserves?.practice[club.id] ?? [])
                for player in held {
                    let first = ledger.signingReport(for: player.id).flatMap { row in
                        row.year == year && (1...18).contains(row.week) ? row.week : nil
                    } ?? 1
                    let booked = ledger.contracts[player.id]?.earnSalary(through: completed, firstWeek: first) ?? 0
                    payroll.legacyOpeningBalance[club.id, default: 0] += booked
                }
            }
            if var lists = ledger.reserves {
                for index in lists.waivers.indices {
                    _ = lists.waivers[index].contract.earnSalary(through: completed)
                }
                ledger.reserves = lists
            }
        }
        ledger.activePayroll = payroll
        market = ledger
    }
}
