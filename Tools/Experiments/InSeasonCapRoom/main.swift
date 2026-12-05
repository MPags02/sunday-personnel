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


struct Result: Encodable {
    let week: Int
    let scheduledReview, lostStarterReview: Bool
    let capShortfall, relief: Int
    let shortlistedBefore, shortlistedAfter: Int
    let signedBefore, signedAfter: Bool
}

let seed: UInt64 = 31913
let team = 0, player = 1053
var career = try Career.firstAppointment(seed: seed)
guard let gm = career.openings.first else { throw CareerError.noVacancy }
try career.acceptJob(gm)
let observedShortfalls = [16: 250, 17: 168]
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

for week in 1...17 {
    precondition(career.week == week)
    guard let knownShortfall = observedShortfalls[week] else {
        try career.advanceWeek()
        continue
    }
    func funding(_ state: Career) throws -> (Veteran, UpgradeFunding) {
        let measured = try measure(state, seed: seed, gm: gm)
        guard let veteran = measured.veterans.first(where: { $0.id == player }),
              let quote = veteran.rivals.first(where: { $0.club == team })?.openRosterUpgrade else {
            fatalError("The observed punter upgrade is absent in this snapshot")
        }
        return (veteran, quote)
    }
    let (before, quoteBefore) = try funding(career)
    let scheduledReview = career.scheduledUpgradeReview
    let lostStarterReview = career.lostStarterReviews[team]?.contains(.p) == true
    let gap = quoteBefore.bookedSalary - quoteBefore.signingRoom
    precondition(gap == knownShortfall && quoteBefore.requiredAnnual <= quoteBefore.clubAnnualValue)
    var funded = career
    let relief = gap + 50
    funded.market?.addRoomForAudit(relief, club: team)
    let (after, quoteAfter) = try funding(funded)
    precondition(quoteAfter.bookedSalary <= quoteAfter.signingRoom)
    precondition(quoteBefore.requiredAnnual == quoteAfter.requiredAnnual)
    try career.advanceWeek()
    try funded.advanceWeek()
    let signedBefore = career.market?.signings?[player]?.week == week
    let signedAfter = funded.market?.signings?[player]?.week == week
    let result = Result(week: week, scheduledReview: scheduledReview, lostStarterReview: lostStarterReview,
                        capShortfall: gap, relief: relief,
                        shortlistedBefore: before.rivalUpgradeSearches, shortlistedAfter: after.rivalUpgradeSearches,
                        signedBefore: signedBefore, signedAfter: signedAfter)
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
}
