import Foundation

let buyer = 0
let veteran = 1053
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let decoder = PropertyListDecoder()

func bonuses(_ ledger: LeagueMarket) -> [Int: BonusProration] {
    (ledger.bonusProration ?? [:]).filter { $0.value.club == buyer }
}

for (week, expectedRelief) in [(16, 250), (17, 168)] {
    let file = directory.appendingPathComponent("week-\(week).plist")
    let opening = try decoder.decode(Career.self, from: Data(contentsOf: file))
    guard let ledger = opening.market, let player = ledger.freeAgents.first(where: { $0.id == veteran }) else {
        fatalError("Missing the recorded market and veteran in Week \(week)")
    }
    let club = opening.clubs[buyer]
    precondition(opening.week == week && opening.lostStarterReviews[buyer]?.contains(.p) == true)
    let direct = try opening.signingOpening(in: ledger, club: club, for: player, releasing: nil)
    let openingRoom = opening.offerRoom(in: ledger, opening: direct, position: .p, years: 1)[0]
    let priority = LeagueMarket.neutralListing(ledger.freeAgents)
    let quotes = try opening.rivalReplacementSearches(in: ledger, priority: priority, user: opening.userClub)
    let candidate = quotes.first(where: { $0.club == buyer })?.candidates.first { $0.playerID == veteran }
    precondition(candidate?.mayRestructure == true && candidate?.releasing == nil,
                 "The filtered Week \(week) replacement did not offer contingent funding")

    var outcome = opening
    try outcome.advanceWeek()
    guard let settled = outcome.market, let signed = settled.signings?[veteran] else {
        fatalError("The Week \(week) replacement did not sign through the normal calendar")
    }
    precondition(signed.club == buyer && signed.week == week && signed.releasedPlayerID == nil)
    precondition(signed.terms.current - openingRoom == expectedRelief)
    precondition(signed.terms.activeSalary?.firstWeek == week && signed.terms.years == 1)
    let earlierBonuses = bonuses(ledger)
    let added = bonuses(settled).filter { earlierBonuses[$0.key] == nil }
    guard added.count == 1, let newBonus = added.first else {
        fatalError("The winning bid did not fund exactly one retained-starter restructure")
    }
    precondition(outcome.clubs[buyer].players.contains { $0.id == newBonus.key })
    let relief = newBonus.value.remaining - newBonus.value.charge(in: 0)
    precondition(relief == expectedRelief)
    for offset in newBonus.value.charges.indices {
        precondition(settled.capRoom(for: outcome.clubs[buyer], year: offset) >= 0)
    }
    var roundAgain = outcome
    try roundAgain.resolveMarketRound(settlingWaivers: false)
    precondition(roundAgain.market?.remainingBonus(for: newBonus.key) == newBonus.value.remaining)

    // Sufficient ordinary room funds the same player without committing any future salary.
    var funded = opening
    var fundedLedger = ledger
    var charges = fundedLedger.dead[buyer] ?? []
    if charges.isEmpty { charges = [0] }
    charges[0] -= expectedRelief + 50
    fundedLedger.dead[buyer] = charges
    funded.market = fundedLedger
    try funded.advanceWeek()
    guard let paid = funded.market else { fatalError("Missing the market after the funded alternative") }
    precondition(paid.signings?[veteran]?.club == buyer && bonuses(paid) == earlierBonuses)

    // Protect the contract if the player is no longer in the market when bidding begins.
    var withdrawn = opening
    withdrawn.market?.freeAgents.removeAll { $0.id == veteran }
    try withdrawn.advanceWeek()
    guard let skipped = withdrawn.market else { fatalError("Missing the market after the withdrawal") }
    precondition(skipped.signings?[veteran] == nil && bonuses(skipped) == earlierBonuses)
    print("Week \(week): signing settled with \(relief) in room from player \(newBonus.key); funded and withdrawn controls passed")
}
