import Foundation
import PersonnelCore
import XCTest

#if TRADE_TESTS
if ProcessInfo.processInfo.environment["TRADE_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("testRemainingSalaryAndReleaseRightsChangeThePriceOfControl", TradeContractTests.testRemainingSalaryAndReleaseRightsChangeThePriceOfControl),
            ("testContractLabelDistinguishesCurrentTermsFromASignedExtension", TradeContractTests.testContractLabelDistinguishesCurrentTermsFromASignedExtension),
            ("testABuyerPricesAOneYearSpringSigningByItsContractSurplus", TradeContractTests.testABuyerPricesAOneYearSpringSigningByItsContractSurplus),
            ("testBothClubsPriceAnExtensionAndCheckItsLastSalary", TradeContractTests.testBothClubsPriceAnExtensionAndCheckItsLastSalary),
            ("testAcceptingACallKeepsOnlyOffersWithAssetsAndRoom", TradeContractTests.testAcceptingACallKeepsOnlyOffersWithAssetsAndRoom),
            ("testTradeOfferIdentifiesAcquiredAndDuplicateRoundPicks", TradeContractTests.testTradeOfferIdentifiesAcquiredAndDuplicateRoundPicks),
            ("testChangingAPlayersDealWithdrawsAnEarlierCall", TradeContractTests.testChangingAPlayersDealWithdrawsAnEarlierCall),
        ])
    ])
}
#endif

struct PickOffer: Encodable {
    let club: Int
    let id, year, round, ownerValue: Int
    let priceMargin: Int
}

struct Candidate {
    let player: Athlete
    let read: Valuation
    let annual: Int
}

struct BuyingClubRead: Encodable {
    let name: String
    let projectedGrade, expectedRole: Double
    let estimate: Int
    let alternativeGrade: Double?
    let alternativeEstimate, directSigningClub, directSigningAnnual: Int?
}

struct TradeResult: Encodable {
    let buyer, pick, ownerValue: Int
    let signedCap, tradedCap, controlCap: Int
    let signedPickCount, tradedPickCount, controlPickCount: Int
    let buyerPayrollChange: Int
    let buyerRead: BuyingClubRead
}

struct CandidateResult: Encodable {
    let player: Int
    let name, position: String
    let age, quotedAnnual, guarantee, staffEstimate: Int
    let projectedRole: Double
    var signing = "No agreement"
    var marketWinner: Int?
    var pickOffers: [PickOffer] = []
    var shopPickOffers: [Int] = []
    var trade: TradeResult?
}

struct IncumbentResult: Encodable {
    let player: Int
    let name, position: String
    let age, annual: Int
    let pickOffers: [PickOffer]
}

struct MarketSample: Encodable {
    let seed: UInt64
    let year, user, quotePercent, springRound: Int
    let club: String
    let regularSeasonRivalTrades: Int
    let candidates: [CandidateResult]
    let incumbentControls: [IncumbentResult]
}

func completedRivalTrades(in career: Career, user: Int) -> Int {
    (career.market?.transactionSeasons?[career.year] ?? []).count { transaction in
        guard transaction.phase == .season, let clubs = transaction.clubIDs, clubs.count == 2,
              let buyer = clubs.first, career.clubs.indices.contains(buyer), !clubs.contains(user) else { return false }
        return transaction.summary.hasPrefix("\(career.clubs[buyer].name) traded ")
    }
}

func offers(in game: Career, for player: Int, owner: Int) throws -> [(PickOffer, TradeProposal)] {
    var offers: [(PickOffer, TradeProposal)] = []
    for buyer in game.clubs.indices where buyer != owner {
        var best: (PickOffer, TradeProposal)?
        for pick in game.availablePicks(buyer) {
            let trade = TradeProposal(id: UInt64(pick.id), buyer: owner, seller: buyer,
                offered: TradeAssets(players: [player]), wanted: TradeAssets(picks: [pick.id]),
                year: game.year, week: game.week)
            let assessment = try game.assess(trade)
            guard assessment.feasible, assessment.acceptable,
                  let value = game.tradeValues(trade, for: owner)?.wanted else { continue }
            let offer = PickOffer(club: buyer, id: pick.id, year: pick.year, round: pick.round,
                                  ownerValue: value, priceMargin: -assessment.difference)
            if let current = best?.0, (current.ownerValue > value || (current.ownerValue == value && current.id < pick.id)) {
                continue
            }
            best = (offer, trade)
        }
        if let best { offers.append(best) }
    }
    return offers.sorted {
        $0.0.ownerValue == $1.0.ownerValue ? $0.0.id < $1.0.id : $0.0.ownerValue > $1.0.ownerValue
    }
}

func candidates(in game: Career, user: Int, limit: Int, quotePercent: Int) -> [Candidate] {
    guard let market = game.market else { return [] }
    let maximumAnnual = market.cap / 64
    return Array(market.freeAgents.compactMap { player -> Candidate? in
        guard player.age >= 25, player.weeksOut == 0 else { return nil }
        let read = game.scoutedContractValue(of: player, for: user)
        guard read.estimate > 0 else { return nil }
        let quoted = (read.estimate * quotePercent + 99) / 100
        let annual = max(750, (quoted + 49) / 50 * 50)
        guard annual <= maximumAnnual else { return nil }
        return Candidate(player: player, read: read, annual: annual)
    }.sorted {
        if $0.read.projectedGrade != $1.read.projectedGrade { return $0.read.projectedGrade > $1.read.projectedGrade }
        if $0.annual != $1.annual { return $0.annual < $1.annual }
        return $0.player.id < $1.player.id
    }.prefix(limit))
}

func buyingClubRead(for player: Athlete, club id: Int, in game: Career, control: Career, ledger: LeagueMarket) -> BuyingClubRead {
    let club = game.clubs[id]
    let read = game.scoutedContractValue(of: player, for: id)
    let room = game.signingRoom(ledger, club: club, signing: player.position)
    let alternative = ledger.freeAgents.lazy.filter { $0.position == player.position && $0.weeksOut == 0 }
        .map { game.scoutedContractValue(of: $0, for: id) }
        .filter { $0.estimate <= room }
        .max { first, second in
            if first.projectedGrade == second.projectedGrade { return first.estimate > second.estimate }
            return first.projectedGrade < second.projectedGrade
        }
    let controlSigning = control.market?.signings?[player.id].flatMap { report -> SigningReport? in
        guard report.year == control.year, report.week == control.week,
              control.clubs[report.club].players.contains(where: { $0.id == player.id }) else { return nil }
        return report
    }
    return BuyingClubRead(name: club.name, projectedGrade: read.projectedGrade, expectedRole: read.expectedRole,
                          estimate: read.estimate, alternativeGrade: alternative?.projectedGrade,
                          alternativeEstimate: alternative?.estimate, directSigningClub: controlSigning?.club,
                          directSigningAnnual: controlSigning?.terms.originalAnnual)
}

func observe(_ candidate: Candidate, in opening: Career, control: Career, user: Int) throws -> CandidateResult {
    let player = candidate.player
    let guarantee = candidate.annual / 5
    var result = CandidateResult(player: player.id, name: player.name, position: player.position.rawValue, age: player.age,
        quotedAnnual: candidate.annual, guarantee: guarantee, staffEstimate: candidate.read.estimate,
        projectedRole: candidate.read.expectedRole)
    var game = opening
    do {
        let terms = try Deal(annual: candidate.annual, years: 1, guaranteed: guarantee, shape: .even)
        try game.makeOffer(to: player.id, deal: terms)
    } catch {
        result.signing = error.localizedDescription
        return result
    }
    try game.resolveMarketRound()
    result.marketWinner = game.market?.signings?[player.id]?.club
    guard result.marketWinner == user, game.clubs[user].players.contains(where: { $0.id == player.id }) else {
        if result.marketWinner != nil { result.signing = "Signed elsewhere" }
        return result
    }
    result.signing = "Signed"
    guard let signedLedger = game.market, let controlLedger = control.market,
          let filed = signedLedger.contracts[player.id] else { throw DealError.notEligible }
    precondition(filed.years == 1 && filed.originalAnnual == candidate.annual, "The signed terms changed")

    var shop = game
    try shop.shop(player.id)
    result.shopPickOffers = shop.availableTradeCalls.filter { $0.wanted.players == [player.id] && $0.offered.players.isEmpty }
        .flatMap(\.offered.picks)
    let available = try offers(in: game, for: player.id, owner: user)
    result.pickOffers = available.map(\.0)
    guard let (pick, trade) = available.first else { return result }

    let signedPickCount = game.availablePicks(user).count
    let signedCap = signedLedger.committed(game.clubs[user])
    let buyerCap = signedLedger.committed(game.clubs[pick.club])
    let read = buyingClubRead(for: player, club: pick.club, in: game, control: control, ledger: signedLedger)
    try game.submitTrade(trade)
    guard let tradedLedger = game.market else { throw DealError.notEligible }
    precondition(game.availablePicks(user).contains { $0.id == pick.id }, "Pick did not transfer")
    precondition(game.clubs[pick.club].players.contains { $0.id == player.id }, "Player did not transfer")
    result.trade = TradeResult(buyer: pick.club, pick: pick.id, ownerValue: pick.ownerValue,
        signedCap: signedCap, tradedCap: tradedLedger.committed(game.clubs[user]),
        controlCap: controlLedger.committed(control.clubs[user]), signedPickCount: signedPickCount,
        tradedPickCount: game.availablePicks(user).count, controlPickCount: control.availablePicks(user).count,
        buyerPayrollChange: tradedLedger.committed(game.clubs[pick.club]) - buyerCap, buyerRead: read)
    return result
}

func measure<T>(_ context: String, _ operation: () throws -> T) -> T {
    do {
        return try operation()
    } catch {
        fputs("\(context): \(error)\n", stderr)
        exit(1)
    }
}

let arguments = CommandLine.arguments
guard (3...5).contains(arguments.count), let seed = UInt64(arguments[1]),
      let limit = Int(arguments[2]), limit > 0,
      let quotePercent = Int(arguments.count >= 4 ? arguments[3] : "108"), (1...200).contains(quotePercent),
      let springRound = Int(arguments.count == 5 ? arguments[4] : "1"), (1...6).contains(springRound) else {
    fputs("Usage: sign-and-trade SEED CANDIDATE_LIMIT [QUOTE_PERCENT [SPRING_ROUND]]\n", stderr)
    exit(2)
}
var opening = measure("Seed \(seed), create first appointment") { try Career.firstAppointment(seed: seed) }
guard let user = opening.openings.first else { throw CareerError.noVacancy }
measure("Seed \(seed), accept first job") { try opening.acceptJob(user) }
// Keep the same first club across both arms, including after a losing season.
opening.staffOffice?.secureJob = true
while !opening.seasonEnded {
    measure("Seed \(seed), advance week \(opening.week)") { try opening.advanceWeek() }
}
let regularSeasonRivalTrades = completedRivalTrades(in: opening, user: user)
measure("Seed \(seed), open retention") { try opening.openRetention() }
measure("Seed \(seed), open free agency") { try opening.openFreeAgency() }
for earlierRound in 1..<springRound {
    measure("Seed \(seed), settle earlier round \(earlierRound)") { try opening.resolveMarketRound() }
}
precondition(opening.market?.round == springRound, "The spring market did not reach the requested round")
var control = opening
measure("Seed \(seed), no-bid round") { try control.resolveMarketRound() }

let results = candidates(in: opening, user: user, limit: limit, quotePercent: quotePercent).map { candidate in
    measure("Seed \(seed), candidate \(candidate.player.id)") {
        try observe(candidate, in: opening, control: control, user: user)
    }
}
let positions = Set(results.filter { $0.signing == "Signed" }.map(\.position))
let incumbentControls = positions.sorted().compactMap { position -> IncumbentResult? in
    guard let incumbent = control.clubs[user].players.first(where: { player in
        player.position.rawValue == position && player.age >= 25 && control.market?.contracts[player.id]?.years == 1
    }), let contract = control.market?.contracts[incumbent.id] else { return nil }
    let pickOffers = measure("Seed \(seed), incumbent \(incumbent.id)") {
        try offers(in: control, for: incumbent.id, owner: user).map(\.0)
    }
    return IncumbentResult(player: incumbent.id, name: incumbent.name, position: position, age: incumbent.age,
        annual: contract.originalAnnual, pickOffers: pickOffers)
}
let sample = MarketSample(seed: seed, year: opening.personnelYear, user: user, quotePercent: quotePercent,
                          springRound: springRound,
                          club: opening.clubs[user].name, regularSeasonRivalTrades: regularSeasonRivalTrades,
                          candidates: results, incumbentControls: incumbentControls)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(sample))
FileHandle.standardOutput.write(Data([10]))
