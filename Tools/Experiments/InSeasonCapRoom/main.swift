import Foundation

struct ClubCap: Encodable {
    let club, roster, cap, committed, room: Int
}

struct Funding: Encodable {
    let club, signingRoom: Int
    let requestedAnnual, bookedSalary: Int?
    let expectedRole: Double
    let freeRosterSpot: Bool
    let reserveExit: Int?
    let roomAfterReserve, bookedSalaryAfterReserve: Int?
    let expectedRoleAfterReserve: Double?
    let sameRoomUpgrade: UpgradeFunding?
    let openRosterUpgrade: UpgradeFunding?
}

struct UpgradeFunding: Encodable {
    let clubAnnualValue, requiredAnnual, bookedSalary, signingRoom: Int
}

struct Veteran: Encodable {
    let id, age, priorSnaps: Int
    let name: String
    let position: Position
    let rivals: [Funding]
    var signedWith, signedAnnual, releaseForSigning: Int?
    let rivalUpgradeSearches: Int
    let rivalDirectUpgradeSearches: Int
}

struct Snapshot: Encodable {
    let seed: UInt64
    let year, week, gm, minimumBookedSalary: Int
    let starterRoleAfterReserveTracked = true
    let upgradeFundingTracked = true
    let clubs: [ClubCap]
    var veterans: [Veteran]
}

func oneYearAsk(player: Athlete, team: GameClub, personal: Valuation, market: LeagueMarket, week: Int) throws -> Deal? {
    let target = market.acceptanceTarget(for: personal)
    let quote = Evaluation.leastExpensiveTerms(upTo: market.cap, terms: { annual in
        // The search bounds are valid one-year salaries and the full amount is guaranteed.
        try! Deal(annual: annual, years: 1, guaranteed: annual, shape: .even)
    }, accepted: { Evaluation.appeal(of: $0, to: player, club: team, value: personal) >= target })
    return try quote?.starting(in: week, guaranteeIsCash: false)
}

func measure(_ career: Career, seed: UInt64, gm: Int) throws -> Snapshot {
    guard let market = career.market, market.phase == .season else { throw DealError.wrongPhase }
    let clubs = career.clubs.map { club in
        let payroll = market.committed(club)
        let room = market.capRoom(for: club)
        return ClubCap(club: club.id, roster: club.players.count, cap: payroll + room, committed: payroll, room: room)
    }
    let candidates = market.freeAgents.compactMap { player -> (Athlete, Int)? in
        guard player.age >= 25, player.weeksOut == 0 else { return nil }
        let snaps = career.priorSeasons(player.id).filter { $0.year == career.year - 1 }.map(\.line.snaps).max() ?? 0
        let minimum = player.position == .k || player.position == .p ? 30 : 200
        return snaps >= minimum ? (player, snaps) : nil
    }.sorted { $0.0.id < $1.0.id }

    let positions = Set(candidates.map { $0.0.position })
    let reserves = Dictionary(uniqueKeysWithValues: career.clubs.filter { $0.id != gm }.map { team in
        let expendable = positions.compactMap { position -> (Position, Int)? in
            let healthy = team.depth(at: position).filter { $0.weeksOut == 0 }
            let seats = position.startingJobs(in: team.plan)
            return career.expendableReserve(at: position, healthy: healthy, seats: seats, club: team, ledger: market)
                .map { (position, $0.id) }
        }
        return (team.id, Dictionary(uniqueKeysWithValues: expendable))
    })
    let lists = career.dueForUpgradeReview
        ? try career.rivalReplacementSearches(in: market, priority: market.freeAgents, user: gm) : []
    let searchesByPlayer = Dictionary(grouping: lists.flatMap(\.candidates), by: \.playerID)

    let veterans = try candidates.map { player, snaps in
        let funding = try career.clubs.filter { $0.id != gm }.map { team in
            let personal = career.agentEvaluation(of: player, for: team.id)
            let quote = try oneYearAsk(player: player, team: team, personal: personal, market: market, week: career.week)
            let room = career.signingRoom(market, club: team, signing: player.position)
            let directOpening = try? career.signingOpening(in: market, club: team, for: player, releasing: nil)
            let exit = reserves[team.id]?[player.position]

            func qualifyingUpgrade(releasing exit: Int?, terms: Deal, room: Int) -> UpgradeFunding? {
                let incumbent = career.weakestStarterRead(team, at: player.position, ledger: market) ?? 50
                let screeningGrade = career.staffGrade(of: player, for: team.id)
                guard screeningGrade + 8 >= incumbent + 6 else { return nil }
                let value = career.evaluation(of: player, for: team.id, releasing: exit)
                guard value.projectedGrade >= Double(incumbent + 6), value.expectedRole >= 0.6 else { return nil }
                return UpgradeFunding(clubAnnualValue: value.estimate, requiredAnnual: terms.originalAnnual,
                                      bookedSalary: terms.current, signingRoom: room)
            }

            var openRosterUpgrade: UpgradeFunding?
            if directOpening != nil, let quote {
                openRosterUpgrade = qualifyingUpgrade(releasing: nil, terms: quote, room: room)
            }
            var releaseRoom: Int?, releaseCost: Int?, releaseRole: Double?, sameRoomUpgrade: UpgradeFunding?
            if let exit, let opening = try? career.signingOpening(in: market, club: team, for: player, releasing: exit) {
                releaseRoom = career.offerRoom(in: market, opening: opening, position: player.position, years: 1).first
                let after = career.agentEvaluation(of: player, for: team.id, releasing: exit)
                releaseRole = after.expectedRole
                let required = try oneYearAsk(player: player, team: opening.club, personal: after,
                                              market: market, week: career.week)
                releaseCost = required?.current
                if let required, let releaseRoom, team.players.count == 53 {
                    sameRoomUpgrade = qualifyingUpgrade(releasing: exit, terms: required, room: releaseRoom)
                }
            }
            return Funding(club: team.id, signingRoom: room, requestedAnnual: quote?.originalAnnual,
                           bookedSalary: quote?.current, expectedRole: personal.expectedRole, freeRosterSpot: directOpening != nil,
                           reserveExit: releaseRoom == nil ? nil : exit, roomAfterReserve: releaseRoom,
                           bookedSalaryAfterReserve: releaseCost, expectedRoleAfterReserve: releaseRole,
                           sameRoomUpgrade: sameRoomUpgrade, openRosterUpgrade: openRosterUpgrade)
        }
        let searches = searchesByPlayer[player.id, default: []]
        return Veteran(id: player.id, age: player.age, priorSnaps: snaps, name: player.name, position: player.position,
                       rivals: funding, rivalUpgradeSearches: searches.count,
                       rivalDirectUpgradeSearches: searches.filter { $0.releasing == nil }.count)
    }
    let minimum = try Deal(annual: LeagueMarket.minimumSalary, years: 1, guaranteed: 0, shape: .even)
        .starting(in: career.week, guaranteeIsCash: false)
    return Snapshot(seed: seed, year: career.year, week: career.week, gm: gm,
                    minimumBookedSalary: minimum.current, clubs: clubs, veterans: veterans)
}



struct RetainedStarterAudit: Encodable {
    let week, shortage, matchedStarters, legalConversions: Int
    let playerID, convertedSalary, roomCreated: Int?
    let signedInProjectedControl, signedAfterConversion: Bool
}

let seed: UInt64 = 31913
let team = 0, veteranID = 1053
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let decoder = PropertyListDecoder()
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for week in [16,17] {
    let path = folder.appendingPathComponent("week-\(week).plist")
    var control = try decoder.decode(Career.self, from: Data(contentsOf: path))
    guard let gm = control.userClub, let ledger = control.market else { fatalError("The snapshot is missing its salary ledger") }
    precondition(control.week == week && control.lostStarterReviews[team]?.contains(.p) == true)
    let snapshot = try measure(control, seed: seed, gm: gm)
    guard let veteran = snapshot.veterans.first(where: { $0.id == veteranID }),
          let offer = veteran.rivals.first(where: { $0.club == team })?.openRosterUpgrade else {
        fatalError("Projected contract rules do not reproduce the baseline roster opening")
    }
    let needed = max(0, offer.bookedSalary - offer.signingRoom)
    let club = control.clubs[team]
    let starters = Position.allCases.flatMap { position in
        club.depth(at: position).prefix(position.startingJobs(in: club.plan))
    }
    let eligible = starters.compactMap { player -> (Athlete, Deal)? in
        guard player.weeksOut == 0, player.age <= 30, ledger.remainingBonus(for: player.id) == 0,
              let deal = ledger.contracts[player.id], deal.years > 1,
              deal.originalAnnual >= player.position.starterSalary else { return nil }
        return (player,deal)
    }
    let plans: [RivalSalaryConversion]
    if needed > 0 {
        plans = eligible.compactMap { player, deal in
            let years = deal.years
            let amount = (needed * years + years - 2) / (years - 1)
            guard let quote = try? control.restructureQuote(player, club: club, amount: amount, ledger: ledger),
                  quote.accepted, quote.fitsCap, quote.roomCreated >= needed else { return nil }
            for offset in 1..<years {
                let charge = amount / years + (offset < amount % years ? 1 : 0)
                guard control.signingRoom(ledger, club: club, signing: .p, offset: offset) >= charge else { return nil }
            }
            return RivalSalaryConversion(player: player, quote: quote)
        }
    } else {
        plans = []
    }
    let selected = plans.min {
        $0.quote.bonus == $1.quote.bonus ? $0.player.id < $1.player.id : $0.quote.bonus < $1.quote.bonus
    }
    var trial = control
    if let selected {
        var revised = ledger
        try trial.postRestructure(selected.player, club: team, quote: selected.quote, ledger: &revised)
        trial.market = revised
    }
    try trial.advanceWeek()
    try control.advanceWeek()
    let result = RetainedStarterAudit(week: week, shortage: needed, matchedStarters: eligible.count, legalConversions: plans.count,
                                      playerID: selected?.player.id, convertedSalary: selected?.quote.bonus,
                                      roomCreated: selected?.quote.roomCreated,
                                      signedInProjectedControl: control.market?.signings?[veteranID]?.week == week,
                                      signedAfterConversion: trial.market?.signings?[veteranID]?.week == week)
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}
