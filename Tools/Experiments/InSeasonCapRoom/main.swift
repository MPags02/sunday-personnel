import Foundation

let buyer = 0
let veteran = 1053
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let decoder = PropertyListDecoder()
var failures = 0

func check(_ condition: Bool, _ message: String, line: Int = #line) {
    guard !condition else { return }
    failures += 1
    print("Failed at line \(line) · \(message)")
}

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
    check(opening.week == week && opening.lostStarterReviews[buyer]?.contains(.p) == true,
          "Week \(week) expected lost-starter review")
    let direct = try opening.signingOpening(in: ledger, club: club, for: player, releasing: nil)
    let openingRoom = opening.offerRoom(in: ledger, opening: direct, position: .p, years: 1)[0]
    let priority = LeagueMarket.neutralListing(ledger.freeAgents)
    let quotes = try opening.rivalReplacementSearches(in: ledger, priority: priority, user: opening.userClub)
    let candidate = quotes.first(where: { $0.club == buyer })?.candidates.first { $0.playerID == veteran }
    let candidateTerms = candidate.map { "\($0.deal.originalAnnual) / \($0.deal.guaranteed)" } ?? "none"
    print("Week \(week) · initial room \(openingRoom), candidate \(candidateTerms), contingent \(candidate?.mayRestructure == true)")
    check(candidate?.mayRestructure == true && candidate?.releasing == nil,
          "Week \(week) replacement did not offer contingent funding")

    var outcome = opening
    try outcome.advanceWeek()
    guard let settled = outcome.market, let signed = settled.signings?[veteran] else {
        check(false, "The Week \(week) replacement did not sign through the normal calendar")
        continue
    }
    print("Week \(week) · signed by \(signed.club) in week \(signed.week), annual \(signed.terms.originalAnnual), booked \(signed.terms.current), prior room \(openingRoom), reason \(signed.reason)")
    check(signed.club == buyer && signed.week == week && signed.releasedPlayerID == nil, "Wrong signing or outgoing player")
    check(signed.terms.current - openingRoom == expectedRelief, "Booked salary and opening room mismatch")
    check(signed.terms.activeSalary?.firstWeek == week && signed.terms.years == 1, "Wrong active salary or term")
    let earlierBonuses = bonuses(ledger)
    let added = bonuses(settled).filter { earlierBonuses[$0.key] == nil }
    guard added.count == 1, let newBonus = added.first else {
        check(false, "The winning bid did not fund exactly one retained-starter restructure (\(added.count))")
        continue
    }
    check(outcome.clubs[buyer].players.contains { $0.id == newBonus.key }, "Restructured player is no longer on the club")
    let relief = newBonus.value.remaining - newBonus.value.charge(in: 0)
    print("Week \(week) · bonus charges \(newBonus.value.charges), room created \(relief)")
    check(relief == expectedRelief, "Wrong bonus relief")
    for offset in newBonus.value.charges.indices {
        check(settled.capRoom(for: outcome.clubs[buyer], year: offset) >= 0, "Cap exceeded in offset \(offset)")
    }
    var roundAgain = outcome
    try roundAgain.resolveMarketRound(settlingWaivers: false)
    check(roundAgain.market?.remainingBonus(for: newBonus.key) == newBonus.value.remaining, "Repeated round changed the posted bonus")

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
    print("Week \(week) · funded control winner \(paid.signings?[veteran]?.club ?? -1), added bonus count \(bonuses(paid).count - earlierBonuses.count)")
    check(paid.signings?[veteran]?.club == buyer && bonuses(paid) == earlierBonuses, "Funded control result changed")

    // An empty market does not reopen an archived signing or post the proposed bonus.
    var withdrawn = opening
    withdrawn.market?.freeAgents = []
    withdrawn.market?.offers = []
    try withdrawn.resolveMarketRound(settlingWaivers: false)
    guard let skipped = withdrawn.market else { fatalError("Missing the market after the withdrawal") }
    let previousSigning = ledger.signings?[veteran]
    let unchangedSigning = skipped.signings?[veteran] == previousSigning
    print("Week \(week) · isolated withdrawal kept previous signing report \(unchangedSigning), added bonus count \(bonuses(skipped).count - earlierBonuses.count)")
    check(unchangedSigning && bonuses(skipped) == earlierBonuses, "Withdrawal altered the archived signing or bonus")

    // A contingent rival offer reaches the same player but loses to a funded GM offer.
    var contested = opening
    guard let gm = contested.userClub else { fatalError("Missing the competing GM") }
    var contestedLedger = ledger
    contestedLedger.freeAgents = [player]
    contestedLedger.offers = []
    var gmCharges = contestedLedger.dead[gm] ?? []
    if gmCharges.isEmpty { gmCharges = [0] }
    gmCharges[0] -= 10_000
    contestedLedger.dead[gm] = gmCharges
    contested.market = contestedLedger
    let outgoing = contested.clubs[gm].depth(at: .p).last?.id
    let annual = 6_000
    let guaranteedCash = annual - annual * (week - 1) / 18
    let offer = try Deal(annual: annual, years: 1, guaranteed: guaranteedCash, shape: .even)
    do {
        try contested.makeOffer(to: veteran, deal: offer, releasing: outgoing)
        try contested.resolveMarketRound(settlingWaivers: false)
        guard let contestedMarket = contested.market, let win = contestedMarket.signings?[veteran] else {
            check(false, "The market did not record the competing GM's signing")
            continue
        }
        print("Week \(week) · competing winner \(win.club), restructured rival \(buyer), bidders \(win.bidders), appended rival bonuses \(bonuses(contestedMarket).count - earlierBonuses.count)")
        check(win.club == gm && win.week == week && win.bidders >= 2, "The contingent rival did not lose a bid to the GM")
        check(bonuses(contestedMarket) == earlierBonuses, "The losing rival's provisional bonus was posted")
    } catch {
        check(false, "The funded GM bid failed to settle · \(error)")
    }
}
print("Settlement replay failures \(failures)")
exit(failures == 0 ? 0 : 1)
