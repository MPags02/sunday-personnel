import Foundation

struct RookiePick {
    let round, club: Int
}

struct CampRookieTotals {
    var leagueSeasons = 0
    var dayThreeSelections = 0
    var dayThreeContractValue = 0
    var dayThreeGuarantees = 0
    var dayThreeCuts = 0
    var dayThreeCharges = 0
    var allCampCharges = 0
    var openingDeadMoney = 0

    mutating func add(_ row: Self) {
        leagueSeasons += row.leagueSeasons
        dayThreeSelections += row.dayThreeSelections
        dayThreeContractValue += row.dayThreeContractValue
        dayThreeGuarantees += row.dayThreeGuarantees
        dayThreeCuts += row.dayThreeCuts
        dayThreeCharges += row.dayThreeCharges
        allCampCharges += row.allCampCharges
        openingDeadMoney += row.openingDeadMoney
    }

    func report(_ label: String) {
        let share = 100 * Double(dayThreeGuarantees) / Double(dayThreeContractValue)
        print("\(label): \(leagueSeasons) league-seasons")
        print("Day-3 selections: \(dayThreeSelections); total value $\(dayThreeContractValue)K; guaranteed $\(dayThreeGuarantees)K (\(String(format: "%.2f", share))%)")
        print("Day-3 cuts by drafting clubs: \(dayThreeCuts); resulting release charges $\(dayThreeCharges)K")
        print("All camp release charges: $\(allCampCharges)K; combined Week 1 current-year dead money: $\(openingDeadMoney)K")
    }
}

enum RookieCampAudit {
    static var cohort = [Int: RookiePick]()
    static var releasedDayThree = Set<Int>()
    static var row = CampRookieTotals()

    static func load(_ career: Career) {
        guard let draft = career.draft, let ledger = career.market else { fatalError("No drafted class") }
        cohort.removeAll()
        releasedDayThree.removeAll()
        row = CampRookieTotals()
        row.leagueSeasons = 1
        for prospect in draft.selected {
            guard let slot = prospect.draftSlot, let club = prospect.teamID,
                  let deal = ledger.contracts[prospect.id] else { fatalError("Missing rookie terms") }
            let round = draft.order[slot - 1].round
            cohort[prospect.id] = RookiePick(round: round, club: club)
            if round >= 4 {
                row.dayThreeSelections += 1
                row.dayThreeGuarantees += deal.guaranteed
                row.dayThreeContractValue += deal.salaries.reduce(0, +)
            }
        }
        precondition(row.dayThreeSelections >= 128)
    }

    static func file(_ id: Int, club: Int, contract: Deal?, extensionDeal: Deal?) {
        let charge = (contract?.releaseCharges.reduce(0, +) ?? 0) + (extensionDeal?.releaseCharges.reduce(0, +) ?? 0)
        row.allCampCharges += charge
        if let pick = cohort[id], pick.round >= 4, pick.club == club, releasedDayThree.insert(id).inserted {
            row.dayThreeCuts += 1
            row.dayThreeCharges += charge
        }
    }
}

let seeds: [UInt64] = [33_201, 33_202, 33_203, 33_204]
let draftYears = 3
var total = CampRookieTotals()
for seed in seeds {
    var game = Career(seed: seed)
    for _ in 0..<draftYears {
        while !game.seasonEnded { try game.advanceReserveAuditWeek() }
        try game.openRetention()
        try game.openFreeAgency()
        for _ in 0..<6 { try game.resolveMarketRound(settlingWaivers: true) }
        try game.beginDraft()
        RookieCampAudit.load(game)
        try game.rollCalendar()
        guard let ledger = game.market else { fatalError("No opening ledger") }
        RookieCampAudit.row.openingDeadMoney = ledger.dead.values.reduce(0) { $0 + ($1.first ?? 0) }
        RookieCampAudit.row.report("Seed \(seed), \(game.year)")
        total.add(RookieCampAudit.row)
    }
}
precondition(total.leagueSeasons == seeds.count * draftYears)
total.report("Matched sample total")
